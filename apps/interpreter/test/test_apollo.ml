(* Plain-assert test executable (repo test style). Requires the CMake
   build (libapollo.so on LD_LIBRARY_PATH, plugin .so files under
   build/). Uses only the debug driver; no physical bulb. *)

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok - %s\n%!" name
  else (
    incr failures;
    Printf.printf "FAIL - %s\n%!" name)

let rec upward_find depth rel dir =
  if depth < 0 then None
  else
    let candidate = Filename.concat dir rel in
    if Sys.file_exists candidate then Some candidate
    else
      let parent = Filename.dirname dir in
      if String.equal parent dir then None
      else upward_find (depth - 1) rel parent

let find_debug_so () =
  upward_find 8 "build/lib/drivers/debug/libapollo_debug.so" (Sys.getcwd ())

let () =
  let registry = Apollo.registry_new () in
  (match find_debug_so () with
  | None -> check "debug plugin .so found in build tree" false
  | Some path ->
      check "load debug plugin"
        (Result.is_ok (Apollo.load_plugin registry path));
      check "unknown driver open is an error"
        (match
           Apollo.open_device registry ~driver:"nope" ~address:(Some "x")
             ~port:(Some 1) ~settle_ms:0
         with
        | Error _ -> true
        | Ok _ -> false);
      (match
         Apollo.open_device registry ~driver:"debug"
           ~address:(Some "127.0.0.1") ~port:(Some 9999) ~settle_ms:0
       with
      | Error msg ->
          Printf.printf "open debug failed: %s\n%!" msg;
          check "debug open" false
      | Ok dev ->
          check "debug on" (Result.is_ok (Apollo.on dev));
          check "debug off" (Result.is_ok (Apollo.off dev));
          check "debug brightness"
            (Result.is_ok (Apollo.brightness dev 50));
          check "debug hsv" (Result.is_ok (Apollo.hsv dev 120 100 100));
          check "debug color_temp"
            (Result.is_ok (Apollo.color_temp dev 2700));
          check "unknown capability is an error"
            (match Apollo.invoke dev ~capability:"nosuchcap" [ 1 ] with
            | Error _ -> true
            | Ok _ -> false);
          check "out-of-range arg is an error"
            (match Apollo.invoke dev ~capability:"brightness" [ 101 ] with
            | Error _ -> true
            | Ok _ -> false);
          (* scheduler surface (plan 4, Task 3) *)
          let sched = Apollo.scheduler_new registry ~worker_count:2 in
          let job =
            Apollo.submit sched dev ~capability:"power" [ 1 ]
          in
          check "scheduler await_ok" (Apollo.await_job job = Ok ());
          let job_err =
            Apollo.submit sched dev ~capability:"nosuchcap" [ 1 ]
          in
          let contains_sub s sub =
            let n = String.length sub and h = String.length s in
            let rec loop i =
              if i + n > h then false
              else if String.sub s i n = sub then true
              else loop (i + 1)
            in
            if n = 0 then true else loop 0
          in
          check "scheduler await error names capability"
            (match Apollo.await_job job_err with
            | Error msg -> contains_sub msg "nosuchcap"
            | Ok _ -> false);
          let job_cancel =
            Apollo.submit sched dev ~capability:"power" [ 0 ]
          in
          let cancelled = Apollo.cancel_job job_cancel in
          check "cancel_job consistent with await"
            (match (cancelled, Apollo.await_job job_cancel) with
            | true, Error _ -> true
            | false, Ok _ -> true
            | _ -> false);
          Apollo.cancel_all sched;
          Apollo.scheduler_free sched);
      check "debug discover returns simulated candidate"
        (match Apollo.discover registry "debug" with
        | Ok [ d ] ->
            d.Apollo.dsc_name = "simulated-device"
            && d.Apollo.dsc_address = "127.0.0.1"
        | _ -> false);
      check "driver_info sees debug"
        (match Apollo.driver_info registry "debug" with
        | Some d -> d.Apollo.d_name = "debug" && d.Apollo.d_default_port = None
        | None -> false));
  Apollo.registry_free registry;
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
