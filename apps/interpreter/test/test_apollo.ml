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
            | Ok _ -> false));
      check "debug discover returns simulated candidate"
        (match Apollo.discover registry "debug" with
        | Ok [ d ] ->
            d.Apollo.dsc_name = "simulated-device"
            && d.Apollo.dsc_address = "127.0.0.1"
        | _ -> false);
      check "driver_info sees debug"
        (match Apollo.driver_info registry "debug" with
        | Some d -> d.Apollo.d_name = "debug" && d.Apollo.d_default_port = Some 9999
        | None -> false));
  Apollo.registry_free registry;
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
