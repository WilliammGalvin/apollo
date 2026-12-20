open Sun_parser
open Ast

type range = Ast.range

type capability = {
  id : string;
  args : (int * int) list;
  settle_ms : int;
}

type driver_info = {
  name : string;
  endpoint_kind : string;
  default_port : int option;
  capabilities : capability list;
}

type device_info = {
  name : string;
  driver : string;
  address : string option;
  port : int option;
  settle_ms : int;
}

type context = { drivers : driver_info list; devices : device_info list }

type diagnostic = {
  range : range;
  message : string;
  severity : [ `Error ];
}
[@@deriving show]

let check_program (ctx : context) (prog : Ast.program) : diagnostic list =
  let diags = ref [] in
  let err range message =
    diags := { range; message; severity = `Error } :: !diags
  in
  let check_int_in_range ~what (value, (range : range)) lo hi =
    if value < lo || value > hi then
      err range
        (Printf.sprintf "%s %d out of range %d-%d" what value lo hi)
  in
  let driver_info_of name =
    List.find_opt
      (fun (d : driver_info) -> String.equal d.name name)
      ctx.drivers
  in
  (* --- duplicate names --- *)
  let seen_targets : (string, unit) Hashtbl.t = Hashtbl.create 16 in
  let declare_target kind name range =
    if Hashtbl.mem seen_targets name then
      err range (Printf.sprintf "duplicate %s name '%s'" kind name)
    else Hashtbl.add seen_targets name ()
  in
  List.iter
    (fun (d : Ast.device) -> declare_target "device" d.name d.name_range)
    prog.devices;
  List.iter
    (fun (g : Ast.group) -> declare_target "group" g.name g.name_range)
    prog.groups;
  let seen_colours : (string, unit) Hashtbl.t = Hashtbl.create 16 in
  List.iter
    (fun (c : Ast.colour) ->
      if Hashtbl.mem seen_colours c.name then
        err c.name_range
          (Printf.sprintf "duplicate colour name '%s'" c.name)
      else Hashtbl.add seen_colours c.name ())
    prog.colours;
  let is_target name = Hashtbl.mem seen_targets name in
  let is_device name =
    List.exists (fun (d : Ast.device) -> String.equal d.name name) prog.devices
  in
  (* --- declarations --- *)
  List.iter
    (fun (d : Ast.device) ->
      check_int_in_range ~what:"port" (d.port, d.port_range) 1 65535;
      (match driver_info_of d.connector with
      | None ->
          err d.connector_range
            (Printf.sprintf "unknown driver '%s'" d.connector)
      | Some _ -> ()))
    prog.devices;
  List.iter
    (fun (c : Ast.colour) ->
      check_int_in_range ~what:"red" (c.r, c.r_range) 0 255;
      check_int_in_range ~what:"green" (c.g, c.g_range) 0 255;
      check_int_in_range ~what:"blue" (c.b, c.b_range) 0 255)
    prog.colours;
  List.iter
    (fun (g : Ast.group) ->
      (if g.members = [] then
         err g.range (Printf.sprintf "group '%s' has no members" g.name));
      List.iter
        (fun (member, range) ->
          if not (is_device member) then
            err range
              (Printf.sprintf "unknown device '%s' in group '%s'" member
                 g.name))
        g.members)
    prog.groups;
  (* --- statements --- *)
  let target_device_names (t : Ast.target) =
    if is_device t.name then [ t.name ]
    else
      match
        List.find_opt
          (fun (g : Ast.group) -> String.equal g.name t.name)
          prog.groups
      with
      | Some g -> List.map fst g.members
      | None -> []
  in
  let validate_args whats ranges args =
    let rec zip args whats ranges =
      match (args, whats, ranges) with
      | ((value, range) :: ta, what :: tw, (lo, hi) :: tr) ->
          check_int_in_range ~what (value, range) lo hi;
          zip ta tw tr
      | _ -> ()
    in
    zip args whats ranges
  in
  let check_capability (t : Ast.target) ~verb ~cap_id ~whats ~fallback
      ~args =
    List.iter
      (fun device_name ->
        let decl =
          List.find_opt
            (fun (d : Ast.device) -> String.equal d.name device_name)
            prog.devices
        in
        match decl with
        | None -> ()
        | Some decl ->
            (match driver_info_of decl.connector with
            | None ->
                (* unknown driver already reported; spec fallback ranges *)
                validate_args whats fallback args
            | Some info -> (
                match
                  List.find_opt
                    (fun (c : capability) -> String.equal c.id cap_id)
                    info.capabilities
                with
                | None ->
                    err t.range
                      (Printf.sprintf
                         "device '%s' driver '%s' does not support %s (missing capability '%s')"
                         device_name decl.connector verb cap_id)
                | Some cap -> validate_args whats cap.args args)))
      (target_device_names t)
  in
  let check_target (t : Ast.target) =
    if not (is_target t.name) then
      err t.range (Printf.sprintf "unknown device or group '%s'" t.name)
  in
  let rec check_block (block : Ast.block) =
    List.iter check_expr block
  and check_expr = function
    | Ast.Log _ -> ()
    | Ast.Wait (n, range) ->
        if n < 0 then
          err range (Printf.sprintf "wait duration %d is negative" n)
    | Ast.DeviceOn t ->
        check_target t;
        check_capability t ~verb:"on" ~cap_id:"power" ~whats:[ "power" ]
          ~fallback:[ (0, 1) ] ~args:[]
    | Ast.DeviceOff t ->
        check_target t;
        check_capability t ~verb:"off" ~cap_id:"power" ~whats:[ "power" ]
          ~fallback:[ (0, 1) ] ~args:[]
    | Ast.DeviceBrightness (t, v) ->
        check_target t;
        check_capability t ~verb:"brightness" ~cap_id:"brightness"
          ~whats:[ "brightness" ] ~fallback:[ (0, 100) ] ~args:[ v ]
    | Ast.DeviceHsv (t, Ast.HsvNumeric { h; s; v }) ->
        check_target t;
        check_capability t ~verb:"hsv" ~cap_id:"hsv"
          ~whats:[ "hue"; "saturation"; "value" ]
          ~fallback:[ (0, 360); (0, 100); (0, 100) ]
          ~args:[ h; s; v ]
    | Ast.DeviceHsv (t, Ast.HsvNamed c) ->
        check_target t;
        check_capability t ~verb:"hsv" ~cap_id:"hsv"
          ~whats:[ "hue"; "saturation"; "value" ]
          ~fallback:[ (0, 360); (0, 100); (0, 100) ]
          ~args:[];
        if not (Hashtbl.mem seen_colours c.name) then
          err c.range (Printf.sprintf "unknown colour '%s'" c.name)
    | Ast.DeviceTemp (t, v) ->
        check_target t;
        check_capability t ~verb:"temp" ~cap_id:"color_temp"
          ~whats:[ "temperature" ] ~fallback:[ (1800, 10000) ] ~args:[ v ]
    | Ast.Loop (count, body, _range) ->
        (match count with
        | Some (n, range) when n < 0 ->
            err range (Printf.sprintf "loop count %d is negative" n)
        | _ -> ());
        check_block body
  in
  check_block prog.main;
  List.rev !diags
