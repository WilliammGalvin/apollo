(** Line-oriented [driver.sun] manifest parser over the Sun lexer.
    Declarative directives only; errors accumulate with positions. *)

type threading = Serial | Per_device | Parallel

type manifest = {
  driver_name : string;
  plugin_file : string;
  abi : int;
  endpoint_kind : string;
  default_port : int option;
  threading : threading;
  capabilities : Sun_check.capability list;
}

val threading_to_string : threading -> string

val parse : string -> (manifest, string list) result
