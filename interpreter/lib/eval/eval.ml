open Sun_parser.Ast

type env = {
  devices : (string, Ffi.light Ctypes.structure Ctypes.ptr) Hashtbl.t;
}

let create_env () = { devices = Hashtbl.create 16 }

let init_device env (dev : device) =
  match dev.connector with
  | "kasa" ->
    let kasa = Ffi.kasa_connector_new () in
    if Ctypes.is_null kasa then
      failwith (Printf.sprintf "Failed to create connector for %s" dev.name);
    let bulb = Ctypes.allocate_n Ffi.light_t ~count:1 in
    let status = Ffi.apollo_light_init bulb dev.host dev.port kasa in
    if status <> 0 then
      failwith (Printf.sprintf "Failed to init device %s: %d" dev.name status);
    Hashtbl.add env.devices dev.name bulb
  | c -> failwith (Printf.sprintf "Unknown connector: %s" c)

let eval_expr env = function
  | Log s -> Printf.printf "%s\n%!" s
  | Wait n -> Unix.sleep n
  | DeviceOn name ->
    let bulb = Hashtbl.find env.devices name in
    ignore (Ffi.apollo_light_on bulb)
  | DeviceOff name ->
    let bulb = Hashtbl.find env.devices name in
    ignore (Ffi.apollo_light_off bulb)
  | DeviceBrightness (name, v) ->
    let bulb = Hashtbl.find env.devices name in
    ignore (Ffi.apollo_light_brightness bulb v)
  | DeviceHsv (name, h, s, v) ->
    let bulb = Hashtbl.find env.devices name in
    ignore (Ffi.apollo_light_hsv bulb h s v)
  | DeviceTemp (name, t) ->
    let bulb = Hashtbl.find env.devices name in
    ignore (Ffi.apollo_light_color_temp bulb t)

let eval_program (prog : program) =
  let env = create_env () in
  List.iter (init_device env) prog.devices;
  List.iter (eval_expr env) prog.main