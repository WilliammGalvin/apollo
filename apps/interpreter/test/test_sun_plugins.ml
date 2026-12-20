(* Plain-assert tests for the driver.sun manifest parser/discovery. *)

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok - %s\n%!" name
  else (
    incr failures;
    Printf.printf "FAIL - %s\n%!" name)

let good = {|@driver kasa
@plugin "libapollo_kasa.so"
@abi 1
@endpoint tcp-host
@default-port 9999
@threading per-device
@capability brightness 0 100 settle 100ms
|}

let () =
  check "manifest parses"
    (match Sun_plugins.parse_manifest good with
    | Ok _ -> true
    | Error _ -> false);
  check "manifest fields"
    (match Sun_plugins.parse_manifest good with
    | Ok m ->
        m.driver_name = "kasa" && m.default_port = Some 9999
        && m.threading = Sun_plugins.Per_device
        && List.length m.capabilities = 1
        && (match m.capabilities with
           | [ c ] -> c.id = "brightness" && c.settle_ms = 100
           | _ -> false)
    | Error _ -> false);
  check "unknown directive is an error"
    (match Sun_plugins.parse_manifest (good ^ "@bogus x\n") with
    | Error _ -> true
    | Ok _ -> false);
  check "missing @driver is an error"
    (match
       Sun_plugins.parse_manifest
         "@plugin \"libx.so\"\n@abi 1\n@endpoint none\n@threading serial\n"
     with
    | Error _ -> true
    | Ok _ -> false);
  check "context has no devices by default"
    ((Sun_plugins.to_context []).devices = []);
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
