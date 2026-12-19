open Sun_parser.Ast

type env = {
  devices : (string, Ffi.light Ctypes.structure Ctypes.ptr) Hashtbl.t;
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
  let connector = Ffi.apollo_create_connector dev.connector in
  if Ctypes.is_null connector then
    failwith (Printf.sprintf "Unknown connector: %s" dev.connector);
  let bulb = Ctypes.allocate_n Ffi.light_t ~count:1 in
  let status = Ffi.apollo_light_init bulb dev.host dev.port connector in
  if status <> 0 then
    failwith (Printf.sprintf "Failed to init device %s: %d" dev.name status);
  Hashtbl.add env.devices dev.name bulb

let find_bulb env name = Hashtbl.find env.devices name

let rec eval_expr env = function
  | Log (s, _) -> Printf.printf "%s\n%!" s
  | Wait (n, _) -> Unix.sleep n
  | DeviceOn t -> ignore (Ffi.apollo_light_on (find_bulb env t.name))
  | DeviceOff t -> ignore (Ffi.apollo_light_off (find_bulb env t.name))
  | DeviceBrightness (t, (v, _)) ->
      ignore (Ffi.apollo_light_brightness (find_bulb env t.name) v)
  | DeviceHsv (t, HsvNumeric { h = (h, _); s = (s, _); v = (v, _) }) ->
      ignore (Ffi.apollo_light_hsv (find_bulb env t.name) h s v)
  | DeviceHsv (_, HsvNamed c) ->
      (* RGB->HSV conversion and named-colour commands are Task 4
         ([Sun_color]); the checker has already verified [c] exists. *)
      failwith
        (Printf.sprintf "named colour '%s': not yet supported" c.name)
  | DeviceTemp (t, (temp, _)) ->
      ignore (Ffi.apollo_light_color_temp (find_bulb env t.name) temp)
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
