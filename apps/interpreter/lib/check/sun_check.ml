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

(** Q9 default: static known set, kept in a single list. *)
let known_drivers = [ "kasa"; "debug" ]

let check_program (prog : Ast.program) : diagnostic list =
  let diags = ref [] in
  let err range message =
    diags := { range; message; severity = `Error } :: !diags
  in
  let check_int_in_range ~what (value, (range : range)) lo hi =
    if value < lo || value > hi then
      err range
        (Printf.sprintf "%s %d out of range %d-%d" what value lo hi)
  in
  (* --- duplicate names --- *)
  (* Devices and groups share one target namespace. *)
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
      if not (List.mem d.connector known_drivers) then
        err d.connector_range
          (Printf.sprintf "unknown driver '%s'" d.connector))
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
    | Ast.DeviceOn t -> check_target t
    | Ast.DeviceOff t -> check_target t
    | Ast.DeviceBrightness (t, v) ->
        check_target t;
        check_int_in_range ~what:"brightness" v 0 100
    | Ast.DeviceHsv (t, Ast.HsvNumeric { h; s; v }) ->
        check_target t;
        check_int_in_range ~what:"hue" h 0 360;
        check_int_in_range ~what:"saturation" s 0 100;
        check_int_in_range ~what:"value" v 0 100
    | Ast.DeviceHsv (t, Ast.HsvNamed c) ->
        check_target t;
        if not (Hashtbl.mem seen_colours c.name) then
          err c.range (Printf.sprintf "unknown colour '%s'" c.name)
    | Ast.DeviceTemp (t, v) ->
        (* Q1 (owner decision): colour temperature is 1800-10000. *)
        check_target t;
        check_int_in_range ~what:"temperature" v 1800 10000
    | Ast.Loop (count, body, _range) ->
        (match count with
        | Some (n, range) when n < 0 ->
            err range (Printf.sprintf "loop count %d is negative" n)
        | _ -> ());
        check_block body
  in
  check_block prog.main;
  List.rev !diags
