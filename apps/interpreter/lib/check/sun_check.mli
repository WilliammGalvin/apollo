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
  endpoint : Ast.endpoint option;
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

val check_program : context -> Ast.program -> diagnostic list
(** All semantic errors in [prog], accumulated (never raises). Driver
    validity and per-verb capability/range checks come from [ctx]
    (discovered plugin manifests); the hard-coded driver list is gone. *)
