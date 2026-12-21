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
      "_build/default/apps/interpreter/bin/main.exe";
      "_build/default/apps/interpreter/bin/apollo.exe";
      "_build/default/bin/main.exe";
      "_build/default/bin/apollo.exe";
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
  (match find_up "build/libapollo.so" with
  | Some p ->
      let dir = Filename.dirname p in
      let prev =
        match Sys.getenv_opt "LD_LIBRARY_PATH" with
        | Some v when v <> "" -> ":" ^ v
        | _ -> ""
      in
      Unix.putenv "LD_LIBRARY_PATH" (dir ^ prev)
  | None -> ());
  (match apollo_bin () with
  | None -> check "apollo binary exists (transition from sun)" false
  | Some bin ->
      check "apollo binary exists (transition from sun)" true;
      let tmp =
        Filename.concat (Filename.temp_dir "" "") "apollo-cli-test-plugins"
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
@capability gate100 0 1 settle 100ms
@capability gate800 0 1 settle 800ms
@capability blocker 0 1 settle 0ms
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
        Filename.concat (Filename.temp_dir "" "") "apollo-cli-test-cfg"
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
            run "devices add testdev --driver debug"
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
            run "devices add testdev --driver debug"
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
            (contains_sub out7 "discovery not supported");
          (* simulated plug: power-only, endpoint none, no address needed;
             registered scene for it checks via the CLI run path only if
             the plug driver is discoverable from lib/drivers *)
          (match find_up "lib/drivers/simulated_plug/driver.sun" with
           | None ->
               check "simulated_plug manifest present in repo" false
           | Some _ ->
               let out8, st8 = run "devices add testplug --driver simulated_plug" in
               check "devices add simulated_plug (endpoint none)"
                 (exit_ok st8 && contains_sub out8 "testplug"));
          (* install-prefix smoke: cmake --install stages the layout and
             the prefixed apollo lists bundled kasa/debug with no plugin
             env vars (run from the tmp dir so no dev-tree fallback) *)
          (match find_up "build/CMakeCache.txt" with
           | None -> check "cmake build tree present for install smoke" false
           | Some cache_path ->
               let build_dir = Filename.dirname cache_path in
               let prefix =
                 Filename.concat (Filename.temp_dir "" "") "apollo-prefix-test"
               in
               let iout, ist =
                 run_cmd
                   (Printf.sprintf "cmake --install %s --prefix %s 2>&1"
                      build_dir prefix)
               in
               let prefixed_bin = Filename.concat prefix "bin/apollo" in
               check "cmake --install succeeds" (exit_ok ist);
               (if not (exit_ok ist) then
                 Printf.eprintf "cmake install output:\n%s\n%!" iout);
               check "install prefix contains bin/apollo"
                 (Sys.file_exists prefixed_bin);
               Unix.putenv "APOLLO_PLUGIN_PATH" "";
               let out9, _ =
                 run_cmd
                   (Printf.sprintf
                      "cd %s && LD_LIBRARY_PATH=%s/lib %s plugins list"
                      prefix prefix prefixed_bin)
               in
               check "prefixed apollo lists bundled kasa and debug"
                 (contains_sub out9 "kasa" && contains_sub out9 "debug")))));
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
