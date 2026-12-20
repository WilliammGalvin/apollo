(* CLI tests: run the built [apollo] binary against a fake external
   fixture plugin in a temp plugins dir. Requires the C build first
   (make test builds CMake before dune test). *)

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

let find_up rel = upward_find 8 rel (Sys.getcwd ())

let apollo_bin () =
  let candidates =
    [
      "apps/interpreter/_build/default/bin/apollo.exe";
      "apps/interpreter/_build/default/bin/main.exe";
      "_build/default/bin/apollo.exe";
      "_build/default/bin/main.exe";
    ]
  in
  let rec pick = function
    | [] -> None
    | rel :: tl -> (
        match find_up rel with Some p -> Some p | None -> pick tl)
  in
  pick candidates

let copy_file src dst =
  let data = In_channel.with_open_bin src In_channel.input_all in
  Out_channel.with_open_bin dst (fun oc -> Out_channel.output_string oc data)

let run_cmd cmd =
  let ic = Unix.open_process_in cmd in
  let out = In_channel.input_all ic in
  let status = Unix.close_process_in ic in
  (out, status)

let contains_sub s sub =
  let n = String.length sub and h = String.length s in
  let rec loop i =
    if i + n > h then false
    else if String.sub s i n = sub then true
    else loop (i + 1)
  in
  if n = 0 then true else loop 0

let () =
  (match apollo_bin () with
  | None -> check "apollo binary exists (transition from sun)" false
  | Some bin ->
      check "apollo binary exists (transition from sun)" true;
      let tmp =
        Filename.concat (Filename.temp_dir ()) "apollo-cli-test-plugins"
      in
      let folder = Filename.concat tmp "fakeplug" in
      (try Unix.mkdir tmp 0o755 with Unix.Unix_error _ -> ());
      (try Unix.mkdir folder 0o755 with Unix.Unix_error _ -> ());
      let manifest =
        {|@driver fakeplug
@plugin "libapollo_fakeplug.so"
@abi 1
@endpoint none
@threading serial
@capability power 0 1 settle 0ms
@capability flaky 0 1 settle 0ms
|}
      in
      let manifest_path = Filename.concat folder "driver.sun" in
      Out_channel.with_open_text manifest_path (fun oc ->
          Out_channel.output_string oc manifest);
      (match find_up "build/test-fixtures/libapollo_fakeplug.so" with
      | None -> check "fakeplug fixture .so exists" false
      | Some so_src ->
          copy_file so_src
            (Filename.concat folder "libapollo_fakeplug.so");
          Unix.putenv "APOLLO_PLUGIN_PATH" tmp;
          let out, _status =
            run_cmd (Printf.sprintf "%s plugins list" bin)
          in
          check "plugins list shows fakeplug"
            (let n = String.length "fakeplug" and h = String.length out in
             let rec loop i =
               i + n <= h
               && (String.sub out i n = "fakeplug" || loop (i + 1))
             in
             loop 0);
          let vout, _vstatus =
            run_cmd (Printf.sprintf "%s plugins verify fakeplug" bin)
          in
          check "plugins verify fakeplug passes"
            (String.length vout > 0
             && (let n = String.length "fakeplug: ok" in
                 let rec loop i =
                   i + n <= String.length vout
                   && (String.sub vout i n = "fakeplug: ok" || loop (i + 1))
                 in
                 loop 0))));
  (* --- devices add/list/show/discover (registry plan Task 5) --- *)
  (match apollo_bin () with
  | None -> check "apollo binary exists for devices tests" false
  | Some bin -> (
      let exit_ok status =
        match status with Unix.WEXITED 0 -> true | _ -> false
      in
      let cfg =
        Filename.concat (Filename.temp_dir ()) "apollo-cli-test-cfg"
      in
      (try Unix.mkdir cfg 0o755 with Unix.Unix_error _ -> ());
      (match find_up "lib/drivers" with
      | None -> check "lib/drivers found for devices tests" false
      | Some drivers_dir ->
          Unix.putenv "XDG_CONFIG_HOME" cfg;
          Unix.putenv "APOLLO_PLUGIN_PATH" drivers_dir;
          let run args =
            run_cmd (Printf.sprintf "%s %s" bin args)
          in
          let out1, st1 =
            run "devices add testdev --driver debug --host 127.0.0.1 --port 9999"
          in
          check "devices add succeeds"
            (exit_ok st1 && contains_sub out1 "testdev");
          let out2, _ = run "devices list" in
          check "devices list shows added device"
            (contains_sub out2 "testdev" && contains_sub out2 "debug");
          let out3, _ = run "devices show testdev" in
          check "devices show prints entry"
            (contains_sub out3 "driver: debug");
          let _out4, st4 =
            run "devices add testdev --driver debug --host 127.0.0.1"
          in
          check "devices add duplicate name fails" (not (exit_ok st4));
          let _out5, st5 =
            run "devices add other --driver nosuchdriver --host 127.0.0.1"
          in
          check "devices add with unknown driver fails"
            (not (exit_ok st5));
          let out6, _ = run "devices discover --driver debug" in
          check "discover on debug returns simulated-device"
            (contains_sub out6 "simulated-device");
          let out7, _ = run "devices discover --driver kasa" in
          check "discover with NULL slot reports not supported"
            (contains_sub out7 "discovery not supported"))));
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
