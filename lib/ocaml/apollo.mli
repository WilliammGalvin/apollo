(** Reusable OCaml API over the C Apollo library ([libapollo.so]).

    This library owns the [dlopen] of [libapollo.so], the ctypes
    structs for the descriptor ABI v1 types, and translation of C
    [apollo_status_t] codes into [(unit, string) result] errors.
    Apps consume this API and never touch ctypes or FFI directly. *)

type registry

val registry_new : unit -> registry
val registry_free : registry -> unit

val load_plugin : registry -> string -> (unit, string) result
val load_directory : registry -> string -> (unit, string) result

type driver_descriptor = {
  d_name : string;
  d_endpoint_kind : string;
  d_default_port : int option;
  d_threading : string;
  d_capabilities : (string * (int * int) list * int) list;
}

val driver_info : registry -> string -> driver_descriptor option

type device

val open_device :
  registry ->
  driver:string ->
  address:string option ->
  port:int option ->
  settle_ms:int ->
  (device, string) result

val invoke :
  device -> capability:string -> int list -> (unit, string) result

val on : device -> (unit, string) result
val off : device -> (unit, string) result
val brightness : device -> int -> (unit, string) result
val hsv : device -> int -> int -> int -> (unit, string) result
val color_temp : device -> int -> (unit, string) result

type discovered = {
  dsc_name : string;
  dsc_address : string;
  dsc_port : int;
}

val discover : registry -> string -> (discovered list, string) result
