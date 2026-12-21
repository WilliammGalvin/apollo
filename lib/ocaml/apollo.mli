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

val close_device : device -> unit
(** Run the driver connector's [destroy] and free the device. Call
    after the scheduler is freed and all jobs are done. *)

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

(** Scheduler (C core, spec section 10): every device command is a job;
    [await_job] blocks the calling thread on the job's C future (the
    foreign call releases the runtime lock) and releases the job. *)

type scheduler
type job

val scheduler_new : registry -> worker_count:int -> scheduler
val submit : scheduler -> device -> capability:string -> int list -> job

type poll_result = Pending | Done of (unit, string) result

val poll_job : job -> poll_result
(** Non-blocking completion check. Raises [Invalid_argument] if the
    job was already awaited or released. Does not take ownership:
    call [release_job] once [Done]. *)

val await_job : job -> (unit, string) result
(** Blocks until the job completes and releases it exactly once.
    Raises [Invalid_argument] on a second await/release. *)

val release_job : job -> unit
(** Release the job without awaiting (cancelling it first if still
    queued). Idempotent: later calls are no-ops. *)

val cancel_job : job -> bool
val cancel_all : scheduler -> unit
val scheduler_free : scheduler -> unit
