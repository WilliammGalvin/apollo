(** Reusable OCaml API over the C Apollo library ([libapollo.so]).

    This library owns the [dlopen] of [libapollo.so], the ctypes
    structs for [apollo_light_t]/[apollo_connector_t], and the
    translation of C [apollo_status_t] codes into [(unit, string)
    result] errors. Apps consume this API and never touch ctypes or
    FFI directly. *)

(** An initialized light. *)
type t

(** A connector (driver) created from the C registry, not yet bound
    to a host/port. *)
type connector

(** Create the named connector (e.g. ["kasa"], ["debug"]).
    [Error] when the C registry has no such connector (NULL). *)
val create_connector : string -> (connector, string) result

(** Initialize a light at [host]/[port] over [connector]. *)
val init : host:string -> port:int -> connector -> (t, string) result

val on : t -> (unit, string) result
val off : t -> (unit, string) result
val brightness : t -> int -> (unit, string) result
val hsv : t -> int -> int -> int -> (unit, string) result
val color_temp : t -> int -> (unit, string) result
