open Ctypes
open Foreign

(** Locate [libapollo.so]: [LD_LIBRARY_PATH]/system search first, then
    the installed layout relative to this executable
    ([<prefix>/lib/libapollo.so] for [<prefix>/bin/...]), then a
    development build tree ([build/libapollo.so] found upward from
    the cwd). This keeps installed binaries runnable without
    [LD_LIBRARY_PATH] assuming no [patchelf] post-step. *)
let lib =
  let exe_dir =
    let dir = Filename.dirname Sys.executable_name in
    if Filename.is_relative dir then Filename.concat (Sys.getcwd ()) dir
    else dir
  in
  let upward_build_lib () =
    let rec search depth dir =
      if depth < 0 then None
      else
        let candidate = Filename.concat dir "build/libapollo.so" in
        if Sys.file_exists candidate then Some candidate
        else
          let parent = Filename.dirname dir in
          if String.equal parent dir then None else search (depth - 1) parent
    in
    search 8 (Sys.getcwd ())
  in
  let candidates =
    [ "libapollo.so"; Filename.concat exe_dir "../lib/libapollo.so" ]
    @ (match upward_build_lib () with Some p -> [ p ] | None -> [])
  in
  let rec try_candidates = function
    | [] -> failwith "libapollo.so: not found (set LD_LIBRARY_PATH or install Apollo)"
    | path :: rest -> (
        try Dl.dlopen ~filename:path ~flags:[ Dl.RTLD_NOW ]
        with Dl.DL_error _ -> try_candidates rest)
  in
  try_candidates candidates

(* --- ctypes layouts mirroring apollo/driver.h (ABI v1) --- *)

type value_struct

let value_t : value_struct structure typ = structure "apollo_value"
let _integer = field value_t "integer" int32_t
let () = seal value_t

type arg_range_struct

let arg_range_t : arg_range_struct structure typ =
  structure "apollo_capability_arg"
let _arg_min = field arg_range_t "min" int
let _arg_max = field arg_range_t "max" int
let () = seal arg_range_t

type capability_struct

let capability_t : capability_struct structure typ =
  structure "apollo_capability"
let _cap_id = field capability_t "id" string
let _cap_arg_count = field capability_t "arg_count" int
let _cap_args = field capability_t "args" (array 3 arg_range_t)
let _cap_settle = field capability_t "settle_ms" int
let _cap_build =
  field capability_t "build"
    (funptr (ptr void @-> ptr value_t @-> int @-> ptr char @-> int @-> returning int))
let () = seal capability_t

type connector_struct

let connector_t : connector_struct structure typ =
  structure "apollo_connector"

type descriptor_struct

let descriptor_t : descriptor_struct structure typ =
  structure "apollo_plugin_descriptor"
let _d_abi = field descriptor_t "abi_version" uint32_t
let _d_struct_size = field descriptor_t "struct_size" uint32_t
let _d_name = field descriptor_t "name" string
let _d_endpoint = field descriptor_t "endpoint_kind" string
let _d_default_port = field descriptor_t "default_port" int
let _d_threading = field descriptor_t "threading" int
let _d_capabilities = field descriptor_t "capabilities" (ptr capability_t)
let _d_capability_count = field descriptor_t "capability_count" ulong
let _d_create =
  field descriptor_t "create"
    (funptr (string @-> int @-> returning (ptr connector_t)))
let _d_discover =
  field descriptor_t "discover"
    (funptr
       ((funptr (ptr void @-> string @-> string @-> int @-> returning void))
        @-> ptr void @-> returning int))
let () = seal descriptor_t

type registry_struct
type device_struct

let registry_t : registry_struct structure typ = structure "apollo_registry"
let device_t : device_struct structure typ = structure "apollo_device"

type registry = registry_struct structure ptr
type device = device_struct structure ptr

let apollo_registry_new_fn =
  foreign ~from:lib "apollo_registry_new" (void @-> returning (ptr registry_t))

let apollo_registry_free_fn =
  foreign ~from:lib "apollo_registry_free" (ptr registry_t @-> returning void)

let apollo_registry_load_plugin_fn =
  foreign ~from:lib "apollo_registry_load_plugin"
    (ptr registry_t @-> string @-> returning int)

let apollo_registry_load_directory_fn =
  foreign ~from:lib "apollo_registry_load_directory"
    (ptr registry_t @-> string @-> returning int)

let apollo_registry_find_driver_fn =
  foreign ~from:lib "apollo_registry_find_driver"
    (ptr registry_t @-> string @-> returning (ptr descriptor_t))

let apollo_device_open_fn =
  foreign ~from:lib "apollo_device_open"
    (ptr registry_t @-> string @-> string @-> int @-> int @-> ptr int
     @-> returning (ptr device_t))

let apollo_device_invoke_fn =
  foreign ~from:lib "apollo_device_invoke"
    (ptr device_t @-> string @-> ptr value_t @-> int @-> returning int)

module Discovery_sink =
  (val (dynamic_funptr
         (ptr void @-> string @-> string @-> int @-> returning void)))

let apollo_device_discover_fn =
  foreign ~from:lib "apollo_device_discover"
    (ptr registry_t @-> string @-> Discovery_sink.t @-> ptr void
     @-> returning int)

let apollo_device_close_fn =
  foreign ~from:lib "apollo_device_close" (ptr device_t @-> returning void)

(* --- scheduler (apollo/scheduler.h) --- *)

type scheduler_struct
type job_struct

let scheduler_t : scheduler_struct structure typ = structure "apollo_scheduler"

type scheduler_options_struct

let scheduler_options_t : scheduler_options_struct structure typ =
  structure "apollo_scheduler_options"
let _opt_worker_count = field scheduler_options_t "worker_count" int
let _opt_now_ms =
  field scheduler_options_t "now_ms"
    (funptr (ptr void @-> returning uint64_t))
let _opt_sleep_until_ms =
  field scheduler_options_t "sleep_until_ms"
    (funptr (uint64_t @-> ptr void @-> returning void))
let _opt_clock_user = field scheduler_options_t "clock_user" (ptr void)
let () = seal scheduler_options_t

let _job_t : job_struct structure typ = structure "apollo_job"

type scheduler = scheduler_struct structure ptr

type job = {
  job_handle : job_struct structure ptr;
  job_capability : string;
  job_taken : bool Atomic.t; (* set once, by await/release: ownership moved *)
}

let apollo_scheduler_new_fn =
  foreign ~from:lib "apollo_scheduler_new"
    (ptr registry_t @-> ptr scheduler_options_t @-> returning (ptr scheduler_t))

let apollo_scheduler_submit_fn =
  foreign ~from:lib "apollo_scheduler_submit"
    (ptr scheduler_t @-> ptr device_t @-> string @-> ptr value_t @-> int
     @-> returning (ptr _job_t))

let apollo_job_await_fn =
  foreign ~from:lib "apollo_job_await" (ptr _job_t @-> returning int)

let apollo_job_poll_fn =
  foreign ~from:lib "apollo_job_poll"
    (ptr _job_t @-> ptr int @-> returning int)

let apollo_job_cancel_fn =
  foreign ~from:lib "apollo_job_cancel" (ptr _job_t @-> returning int)

let apollo_job_release_fn =
  foreign ~from:lib "apollo_job_release" (ptr _job_t @-> returning void)

let apollo_scheduler_cancel_all_fn =
  foreign ~from:lib "apollo_scheduler_cancel_all"
    (ptr scheduler_t @-> returning void)

let apollo_scheduler_free_fn =
  foreign ~from:lib "apollo_scheduler_free" (ptr scheduler_t @-> returning void)

let status_name = function
  | 0 -> "APOLLO_OK"
  | -1 -> "APOLLO_ERR_CONNECT"
  | -2 -> "APOLLO_ERR_SEND"
  | -3 -> "APOLLO_ERR_TIMEOUT"
  | -4 -> "APOLLO_ERR_UNSUPPORTED"
  | -5 -> "APOLLO_ERR_INVALID_PLUGIN"
  | -6 -> "APOLLO_ERR_ABI"
  | -7 -> "APOLLO_ERR_INVALID_ARG"
  | -8 -> "APOLLO_ERR_CANCELLED"
  | n -> Printf.sprintf "unknown status %d" n

let check_status symbol status =
  if status = 0 then Ok ()
  else
    Error (Printf.sprintf "%s failed: %s (%d)" symbol (status_name status) status)

let registry_new () =
  let r = apollo_registry_new_fn () in
  if is_null r then failwith "apollo_registry_new failed";
  r
let registry_free r = apollo_registry_free_fn r

let load_plugin r path =
  check_status "apollo_registry_load_plugin"
    (apollo_registry_load_plugin_fn r path)

let load_directory r dir =
  check_status "apollo_registry_load_directory"
    (apollo_registry_load_directory_fn r dir)

type driver_descriptor = {
  d_name : string;
  d_endpoint_kind : string;
  d_default_port : int option;
  d_threading : string;
  d_capabilities : (string * (int * int) list * int) list;
}

let threading_name = function
  | 0 -> "serial"
  | 1 -> "per-device"
  | 2 -> "parallel"
  | n -> Printf.sprintf "unknown(%d)" n

let driver_info r name =
  let found = apollo_registry_find_driver_fn r name in
  if is_null found then None
  else
    let d = !@found in
    let caps_ptr = getf d _d_capabilities in
    let count = Unsigned.ULong.to_int (getf d _d_capability_count) in
    let caps =
      let rec loop i acc =
        if i >= count then List.rev acc
        else
          let cap = !@(caps_ptr +@ i) in
          let args_arr = getf cap _cap_args in
          let argc = getf cap _cap_arg_count in
          let ranges =
            let rec loop2 a acc2 =
              if a >= argc then List.rev acc2
              else
                let ar = CArray.get args_arr a in
                loop2 (a + 1) ((getf ar _arg_min, getf ar _arg_max) :: acc2)
            in
            loop2 0 []
          in
          loop (i + 1)
            ((getf cap _cap_id, ranges, getf cap _cap_settle) :: acc)
      in
      loop 0 []
    in
    let port = getf d _d_default_port in
    Some
      {
        d_name = getf d _d_name;
        d_endpoint_kind = getf d _d_endpoint;
        d_default_port = (if port = 0 then None else Some port);
        d_threading = threading_name (getf d _d_threading);
        d_capabilities = caps;
      }

let open_device r ~driver ~address ~port ~settle_ms =
  let status = allocate int 0 in
  let dev =
    apollo_device_open_fn r driver
      (match address with Some a -> a | None -> "")
      (match port with Some p -> p | None -> 0)
      settle_ms status
  in
  if is_null dev then
    Error
      (Printf.sprintf "apollo_device_open(%s) failed: %s (%d)" driver
         (status_name !@status) !@status)
  else Ok dev

let close_device dev = apollo_device_close_fn dev

let args_out_of_int32_range args =
  List.exists (fun v -> v > 2_147_483_647 || v < -2_147_483_648) args

let invoke dev ~capability args =
  if args_out_of_int32_range args then
    Error "capability argument out of int32 range"
  else
  let n = List.length args in
  let arr = allocate_n value_t ~count:(max 1 n) in
  List.iteri
    (fun i v -> setf (!@(arr +@ i)) _integer (Int32.of_int v))
    args;
  check_status "apollo_device_invoke"
    (apollo_device_invoke_fn dev capability arr n)

let on dev = invoke dev ~capability:"power" [ 1 ]
let off dev = invoke dev ~capability:"power" [ 0 ]
let brightness dev v = invoke dev ~capability:"brightness" [ v ]
let hsv dev h s v = invoke dev ~capability:"hsv" [ h; s; v ]
let color_temp dev t = invoke dev ~capability:"color_temp" [ t ]

type discovered = {
  dsc_name : string;
  dsc_address : string;
  dsc_port : int;
}

let discover r driver =
  let results = ref [] in
  Discovery_sink.with_fun
    (fun _user name address port ->
      results :=
        { dsc_name = name; dsc_address = address; dsc_port = port }
        :: !results)
    (fun sink ->
      let status = apollo_device_discover_fn r driver sink null in
      match check_status "apollo_device_discover" status with
      | Ok () -> Ok (List.rev !results)
      | Error _ as e -> e)

let scheduler_new registry ~worker_count =
  let opts = make scheduler_options_t in
  setf opts _opt_worker_count worker_count;
  (* clock fields stay NULL (zeroed by [make]): production clocks *)
  let s = apollo_scheduler_new_fn registry (addr opts) in
  if is_null s then failwith "apollo_scheduler_new failed";
  s

let submit scheduler dev ~capability args =
  if args_out_of_int32_range args then
    invalid_arg "apollo submit: capability argument out of int32 range";
  let n = List.length args in
  let arr = allocate_n value_t ~count:(max 1 n) in
  List.iteri
    (fun i v -> setf (!@(arr +@ i)) _integer (Int32.of_int v))
    args;
  let handle = apollo_scheduler_submit_fn scheduler dev capability arr n in
  if is_null handle then
    failwith (Printf.sprintf "apollo_scheduler_submit(%s) failed" capability);
  {
    job_handle = handle;
    job_capability = capability;
    job_taken = Atomic.make false;
  }

let take_job job what =
  if Atomic.exchange job.job_taken true then
    invalid_arg (Printf.sprintf "apollo %s: job already awaited or released" what)

type poll_result = Pending | Done of (unit, string) result

let poll_job job =
  if Atomic.get job.job_taken then
    invalid_arg "apollo poll_job: job already awaited or released";
  let status = allocate int 0 in
  if apollo_job_poll_fn job.job_handle status <> 0 then
    Done
      (match check_status "apollo_job_await" !@status with
      | Ok () -> Ok ()
      | Error msg ->
          Error (Printf.sprintf "capability %s: %s" job.job_capability msg))
  else Pending

let release_job job =
  if not (Atomic.exchange job.job_taken true) then
    apollo_job_release_fn job.job_handle

(** Blocks until the job completes, then releases it exactly once. The
    foreign await releases the OCaml runtime lock while in C, so other
    threads (branch threads) proceed concurrently. *)
let await_job job =
  take_job job "await_job";
  let status = apollo_job_await_fn job.job_handle in
  apollo_job_release_fn job.job_handle;
  match check_status "apollo_job_await" status with
  | Ok () -> Ok ()
  | Error msg ->
      Error (Printf.sprintf "capability %s: %s" job.job_capability msg)

let cancel_job job =
  if Atomic.get job.job_taken then false
  else apollo_job_cancel_fn job.job_handle <> 0

let cancel_all scheduler = apollo_scheduler_cancel_all_fn scheduler

let scheduler_free scheduler = apollo_scheduler_free_fn scheduler
