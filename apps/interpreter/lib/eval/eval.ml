open Sun_parser.Ast

type env = {
  devices : (string, Apollo.t) Hashtbl.t;
  colours : (string, int * int * int) Hashtbl.t;
  groups : (string, string list) Hashtbl.t;
}

let create_env () =
  {
    devices = Hashtbl.create 16;
    colours = Hashtbl.create 16;
    groups = Hashtbl.create 16;
  }

let init_device env (dev : device) =
  let connector =
    match Apollo.create_connector dev.connector with
    | Ok connector -> connector
    | Error msg ->
        failwith (Printf.sprintf "device %s: %s" dev.name msg)
  in
  let bulb =
    match Apollo.init ~host:dev.host ~port:dev.port connector with
    | Ok bulb -> bulb
    | Error msg ->
        failwith
          (Printf.sprintf "Failed to init device %s: %s" dev.name msg)
  in
  Hashtbl.add env.devices dev.name bulb

let find_bulb env name =
  match Hashtbl.find_opt env.devices name with
  | Some bulb -> bulb
  | None ->
      failwith (Printf.sprintf "unknown device '%s'" name)

(** Expand a target name to its device names at command time: a device
    expands to itself; a group expands to its members in declaration
    order. (Flat groups only; the checker has already rejected unknown
    or nested targets.) *)
let expand_target env (t : target) =
  if Hashtbl.mem env.devices t.name then [ t.name ]
  else
    match Hashtbl.find_opt env.groups t.name with
    | Some members -> members
    | None ->
        failwith
          (Printf.sprintf "unknown device or group '%s'" t.name)

(** Run [command] against every device [t] expands to. A native
    failure aborts execution, naming the device (Q8 partial-failure
    semantics remain an open decision; abort-on-first-failure is the
    plan's recommended default and never reports silent success). *)
let apply_to_target env (t : target) command =
  List.iter
    (fun device_name ->
      match command (find_bulb env device_name) with
      | Ok () -> ()
      | Error msg ->
          failwith (Printf.sprintf "device %s: %s" device_name msg))
    (expand_target env t)

let sleep_ms ms =
  (* Durations arrive normalized to milliseconds (lexer); [Wait] values
     were range-checked non-negative by the checker. *)
  let seconds = ms / 1000 and remainder_ms = ms mod 1000 in
  if seconds > 0 then Unix.sleep seconds;
  if remainder_ms > 0 then
    ignore (Unix.select [] [] [] (float_of_int remainder_ms /. 1000.) )

let rec eval_expr env = function
  | Log (s, _) -> Printf.printf "%s\n%!" s
  | Wait (ms, _) -> sleep_ms ms
  | DeviceOn t -> apply_to_target env t Apollo.on
  | DeviceOff t -> apply_to_target env t Apollo.off
  | DeviceBrightness (t, (v, _)) ->
      apply_to_target env t (fun bulb -> Apollo.brightness bulb v)
  | DeviceHsv (t, HsvNumeric { h = (h, _); s = (s, _); v = (v, _) }) ->
      apply_to_target env t (fun bulb -> Apollo.hsv bulb h s v)
  | DeviceHsv (t, HsvNamed c) ->
      let rgb =
        match Hashtbl.find_opt env.colours c.name with
        | Some rgb -> rgb
        | None ->
            failwith (Printf.sprintf "unknown colour '%s'" c.name)
      in
      let h, s, v = Sun_color.rgb_to_hsv rgb in
      apply_to_target env t (fun bulb -> Apollo.hsv bulb h s v)
  | DeviceTemp (t, (temp, _)) ->
      apply_to_target env t (fun bulb -> Apollo.color_temp bulb temp)
  | Loop (count, body, _) ->
      (match count with
      | Some (n, _) ->
          for _ = 1 to n do
            List.iter (eval_expr env) body
          done
      | None ->
          let rec forever () =
            List.iter (eval_expr env) body;
            forever ()
          in
          forever ())

let eval_program (prog : program) =
  let env = create_env () in
  List.iter (init_device env) prog.devices;
  List.iter
    (fun (c : colour) -> Hashtbl.add env.colours c.name (c.r, c.g, c.b))
    prog.colours;
  List.iter
    (fun (g : group) ->
      Hashtbl.add env.groups g.name (List.map fst g.members))
    prog.groups;
  List.iter (eval_expr env) prog.main
