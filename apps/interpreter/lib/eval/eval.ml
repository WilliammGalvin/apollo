open Sun_parser.Ast

(** Raised when [interrupt] (SIGINT) stops the program. [main] maps
    this to exit status 130 after the scheduler has cancelled queued
    jobs and awaited running ones. *)
exception Interrupted

(** Program-wide stop flag: set by [interrupt] or by the first failing
    parallel branch. Branch sleeps and [loop inf] iterations poll it. *)
let stopped = Atomic.make false

let current_scheduler : Apollo.scheduler option ref = ref None

(** SIGINT entry point (installed by [bin/main.ml]): set the stop flag
    and cancel every queued job. Running jobs complete (bounded by
    driver send timeouts); branch sleeps wake within one 10ms slice. *)
let interrupt () =
  Atomic.set stopped true;
  Option.iter Apollo.cancel_all !current_scheduler

let check_stopped () = if Atomic.get stopped then raise Interrupted

type env = {
  registry : Apollo.registry;
  scheduler : Apollo.scheduler;
  devices : (string, Apollo.device) Hashtbl.t;
  colours : (string, int * int * int) Hashtbl.t;
  groups : (string, string list) Hashtbl.t;
}

let load_plugins_into registry =
  let plugins, _errs =
    Sun_plugins.discover (Sun_plugins.default_plugin_dirs ())
  in
  List.iter
    (fun (p : Sun_plugins.plugin) ->
      match Apollo.load_plugin registry p.plugin_path with
      | Ok () -> ()
      | Error msg ->
          (* Development fallback: CMake build-tree plugin directory. *)
          let loaded =
            match Sun_plugins.upward_find ("build/lib/drivers/" ^ p.info.name) with
            | Some dir -> Apollo.load_directory registry dir = Ok ()
            | None -> false
          in
          if not loaded then
            failwith
              (Printf.sprintf "plugin '%s' (%s) failed to load: %s" p.info.name
                 p.plugin_path msg))
    plugins

let create_env () =
  let registry = Apollo.registry_new () in
  load_plugins_into registry;
  let scheduler = Apollo.scheduler_new registry ~worker_count:0 in
  {
    registry;
    scheduler;
    devices = Hashtbl.create 16;
    colours = Hashtbl.create 16;
    groups = Hashtbl.create 16;
  }

(** Resolve a program device declaration to an effective
    [Sun_check.device_info] using [ctx]: registered form takes the
    registry entry; inline form synthesizes one. Port precedence:
    explicit inline/registry port > manifest default port. *)
let resolve_device (ctx : Sun_check.context) (dev : device) :
    Sun_check.device_info =
  let with_default_port (info : Sun_check.device_info) =
    match info.port with
    | Some _ -> info
    | None -> (
        match
          List.find_opt
            (fun (di : Sun_check.driver_info) ->
              String.equal di.name info.driver)
            ctx.drivers
        with
        | Some di -> { info with port = di.default_port }
        | None -> info)
  in
  match dev.ref_ with
  | Registered n -> (
      match
        List.find_opt
          (fun (di : Sun_check.device_info) -> String.equal di.name n)
          ctx.devices
      with
      | Some info -> with_default_port info
      | None ->
          failwith
            (Printf.sprintf "device %s: unknown registered device '%s'" dev.name n))
  | Inline { driver; endpoint; port } -> (
      match
        List.find_opt
          (fun (di : Sun_check.driver_info) -> String.equal di.name driver)
          ctx.drivers
      with
      | None ->
          failwith (Printf.sprintf "device %s: unknown driver '%s'" dev.name driver)
      | Some _di ->
          with_default_port
            {
              Sun_check.name = dev.name;
              driver;
              endpoint;
              port;
              settle_ms = Option.value ~default:0 dev.settle_ms;
            })

let init_device env ctx (dev : device) =
  let info = resolve_device ctx dev in
  let address =
    match info.endpoint with
    | Some (Address a) -> Some a
    | Some (Id i) -> Some i
    | None -> None
  in
  let bulb =
    match
      Apollo.open_device env.registry ~driver:info.driver
        ~address ~port:info.port ~settle_ms:info.settle_ms
    with
    | Ok bulb -> bulb
    | Error msg ->
        failwith (Printf.sprintf "device %s: %s" dev.name msg)
  in
  Hashtbl.add env.devices dev.name bulb

let find_bulb env name =
  match Hashtbl.find_opt env.devices name with
  | Some bulb -> bulb
  | None -> failwith (Printf.sprintf "unknown device '%s'" name)

let expand_target env (t : target) =
  if Hashtbl.mem env.devices t.name then [ t.name ]
  else
    match Hashtbl.find_opt env.groups t.name with
    | Some members -> members
    | None -> failwith (Printf.sprintf "unknown device or group '%s'" t.name)

let contains_sub haystack needle =
  let n = String.length needle and h = String.length haystack in
  let rec loop i =
    if i + n > h then false
    else if String.sub haystack i n = needle then true
    else loop (i + 1)
  in
  if n = 0 then true else loop 0

(** Await one submitted job by polling, so the main thread keeps
    running OCaml bytecode and the SIGINT handler can actually run:
    on interrupt, queued jobs are cancelled scheduler-wide, a running
    job is awaited to completion, and [Interrupted] is raised. The
    job is released exactly once on every path. Errors name the
    device and abort (existing failure semantics). *)
let await_command env device_name job =
  let rec drain () =
    match Apollo.poll_job job with
    | Apollo.Done _ -> ()
    | Apollo.Pending ->
        Thread.delay 0.001;
        drain ()
  in
  let rec loop () =
    match Apollo.poll_job job with
    | Apollo.Done (Ok ()) -> Apollo.release_job job
    | Apollo.Done (Error msg) ->
        Apollo.release_job job;
        if
          Atomic.get stopped && contains_sub msg "APOLLO_ERR_CANCELLED"
        then raise Interrupted
        else failwith (Printf.sprintf "device %s: %s" device_name msg)
    | Apollo.Pending ->
        (try check_stopped ()
         with Interrupted ->
           Apollo.cancel_all env.scheduler;
           drain ();
           Apollo.release_job job;
           raise Interrupted);
        Thread.delay 0.001;
        loop ()
  in
  loop ()

(** Submit one device command to the scheduler and await it. *)
let run_command env device_name capability args =
  check_stopped ();
  let bulb = find_bulb env device_name in
  let job = Apollo.submit env.scheduler bulb ~capability args in
  await_command env device_name job

(** Sequential context: group members submit+await one at a time in
    declaration order (Q8: abort on the first failing member).
    Inside a [parallel:] branch, a group submits all member jobs
    first, then awaits them all; a failure cancels sibling queued
    jobs and names the failing member. *)
let apply_command env ~in_parallel t capability args =
  let members = expand_target env t in
  if in_parallel && List.length members > 1 then (
    let jobs =
      List.map
        (fun device_name ->
          check_stopped ();
          ( device_name,
            Apollo.submit env.scheduler (find_bulb env device_name)
              ~capability args ))
        members
    in
    let rec await_all = function
      | [] -> ()
      | (device_name, job) :: rest ->
          (try await_command env device_name job with e ->
           Apollo.cancel_all env.scheduler;
           List.iter (fun (_n, j) -> Apollo.release_job j) rest;
           raise e);
          await_all rest
    in
    await_all jobs)
  else
    List.iter (fun device_name -> run_command env device_name capability args) members

(** Per-branch sleep: 10ms slices so [interrupt] wakes promptly
    instead of after the full wait / settle gate. *)
let sleep_ms ms =
  let deadline = Unix.gettimeofday () +. (float_of_int ms /. 1000.) in
  let rec loop () =
    check_stopped ();
    let remaining = deadline -. Unix.gettimeofday () in
    if remaining > 0. then (
      ignore (Unix.select [] [] [] (min 0.01 remaining));
      loop ())
  in
  loop ()

let rec eval_expr env ~in_parallel = function
  | Log (s, _) -> Printf.printf "%s\n%!" s
  | Wait (ms, _) -> sleep_ms ms
  | DeviceOn t -> apply_command env ~in_parallel t "power" [ 1 ]
  | DeviceOff t -> apply_command env ~in_parallel t "power" [ 0 ]
  | DeviceBrightness (t, (v, _)) ->
      apply_command env ~in_parallel t "brightness" [ v ]
  | DeviceHsv (t, HsvNumeric { h = (h, _); s = (s, _); v = (v, _) }) ->
      apply_command env ~in_parallel t "hsv" [ h; s; v ]
  | DeviceHsv (t, HsvNamed c) ->
      let rgb =
        match Hashtbl.find_opt env.colours c.name with
        | Some rgb -> rgb
        | None -> failwith (Printf.sprintf "unknown colour '%s'" c.name)
      in
      let h, s, v = Sun_color.rgb_to_hsv rgb in
      apply_command env ~in_parallel t "hsv" [ h; s; v ]
  | DeviceTemp (t, (temp, _)) ->
      apply_command env ~in_parallel t "color_temp" [ temp ]
  | Loop (count, body, _) ->
      (match count with
      | Some (n, _) ->
          for _ = 1 to n do
            check_stopped ();
            List.iter (eval_expr env ~in_parallel) body
          done
      | None ->
          let rec forever () =
            check_stopped ();
            List.iter (eval_expr env ~in_parallel) body;
            forever ()
          in
          forever ())
  | Parallel (branches, _) ->
      (* Fork-join: one thread per branch. The first real error sets
         the stop flag, cancels queued jobs scheduler-wide, and is
         re-raised after the join -- execution never continues past
         the block on error. Device tables are read-only here (init
         ran sequentially before [start:]). *)
      let n = List.length branches in
      let results : exn option array = Array.make n None in
      let done_flags = Array.init n (fun _ -> Atomic.make false) in
      let run_branch i branch =
        (try eval_expr env ~in_parallel:true branch
         with e ->
           results.(i) <- Some e;
           Atomic.set stopped true;
           Apollo.cancel_all env.scheduler);
        Atomic.set done_flags.(i) true
      in
      let threads =
        List.mapi (fun i branch -> Thread.create (run_branch i) branch) branches
      in
      (* Poll-join instead of a bare [Thread.join]: the main thread
         stays in bytecode, so a SIGINT handler can set [stopped] and
         queued jobs get cancelled while branches wind down. *)
      let join_one i t =
        let cancelled = ref false in
        let rec loop () =
          if not (Atomic.get done_flags.(i)) then (
            if Atomic.get stopped && not !cancelled then (
              cancelled := true;
              Apollo.cancel_all env.scheduler);
            ignore (Unix.select [] [] [] 0.001);
            loop ())
        in
        loop ();
        Thread.join t
      in
      List.iteri join_one threads;
      let first_error =
        (* 0 = no result, 1 = Interrupted, 2 = a real error *)
        let kind_of = function
          | None -> 0
          | Some e -> (match e with Interrupted -> 1 | _ -> 2)
        in
        let rec find_kind want i =
          if i >= n then None
          else if kind_of results.(i) = want then results.(i)
          else find_kind want (i + 1)
        in
        (* a real branch error outranks the Interrupted results that
           the stop flag then caused in sibling branches *)
        match find_kind 2 0 with
        | Some _ as e -> e
        | None -> find_kind 1 0
      in
      (match first_error with None -> () | Some e -> raise e)

let eval_program (ctx : Sun_check.context) (prog : program) =
  Atomic.set stopped false;
  let env = create_env () in
  current_scheduler := Some env.scheduler;
  let outcome =
    try
      List.iter (init_device env ctx) prog.devices;
      List.iter
        (fun (c : colour) -> Hashtbl.add env.colours c.name (c.r, c.g, c.b))
        prog.colours;
      List.iter
        (fun (g : group) ->
          Hashtbl.add env.groups g.name (List.map fst g.members))
        prog.groups;
      List.iter (eval_expr env ~in_parallel:false) prog.main;
      None
    with e -> Some e
  in
  Apollo.scheduler_free env.scheduler;
  current_scheduler := None;
  Hashtbl.iter (fun _name bulb -> Apollo.close_device bulb) env.devices;
  Apollo.registry_free env.registry;
  match outcome with None -> () | Some e -> raise e
