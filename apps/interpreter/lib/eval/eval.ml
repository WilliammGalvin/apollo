open Sun_parser.Ast

type env = {
  registry : Apollo.registry;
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
      | Error _ ->
          (* Development fallback: CMake build-tree plugin directory. *)
          (match Sun_plugins.upward_find ("build/lib/drivers/" ^ p.info.name) with
          | Some dir -> ignore (Apollo.load_directory registry dir)
          | None -> ()))
    plugins

let create_env () =
  let registry = Apollo.registry_new () in
  load_plugins_into registry;
  {
    registry;
    devices = Hashtbl.create 16;
    colours = Hashtbl.create 16;
    groups = Hashtbl.create 16;
  }

let init_device env (dev : device) =
  let bulb =
    match dev.ref_ with
    | Inline { driver; address; port } -> (
        match
          Apollo.open_device env.registry ~driver ~address ~port
            ~settle_ms:(Option.value ~default:0 dev.settle_ms)
        with
        | Ok bulb -> bulb
        | Error msg ->
            failwith (Printf.sprintf "device %s: %s" dev.name msg))
    | Registered _ ->
        failwith
          (Printf.sprintf
             "device %s: registered devices require a registry context \
              (use 'apollo run')"
             dev.name)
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

let apply_to_target env (t : target) command =
  List.iter
    (fun device_name ->
      match command (find_bulb env device_name) with
      | Ok () -> ()
      | Error msg ->
          failwith (Printf.sprintf "device %s: %s" device_name msg))
    (expand_target env t)

let sleep_ms ms =
  let seconds = ms / 1000 and remainder_ms = ms mod 1000 in
  if seconds > 0 then Unix.sleep seconds;
  if remainder_ms > 0 then
    ignore (Unix.select [] [] [] (float_of_int remainder_ms /. 1000.))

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
        | None -> failwith (Printf.sprintf "unknown colour '%s'" c.name)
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
