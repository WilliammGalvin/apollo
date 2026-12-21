(* Plain-assert tests for the devices.sun registry parser/store. *)

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok - %s\n%!" name
  else (
    incr failures;
    Printf.printf "FAIL - %s\n%!" name)

let () =
  let src =
    {|@device kitchen_bulb using "kasa" address "10.88.111.62"
@timing kitchen_bulb settle 800ms
|}
  in
  check "registry parses with timing"
    (match Registry_parser.parse_string src with
     | Ok entries -> (List.hd entries).settle_ms = 800
     | Error _ -> false);
  check "registry entry fields"
    (match Registry_parser.parse_string src with
     | Ok [ e ] ->
         e.name = "kitchen_bulb" && e.driver = "kasa"
         && e.address = Some "10.88.111.62" && e.device_id = None
         && e.port = None
     | _ -> false);
  check "timing for unknown device is an error"
    (match
       Registry_parser.parse_string "@timing nope settle 5ms\n"
     with
     | Error _ -> true
     | Ok _ -> false);
  check "id and port parse"
    (match
       Registry_parser.parse_string
         {|@device desk using "hue" id "bridge-1/living" port 8080 settle 10ms
|}
     with
     | Ok [ e ] ->
         e.device_id = Some "bridge-1/living" && e.port = Some 8080
         && e.settle_ms = 10
     | _ -> false);
  (* atomic store: round-trip + corruption guard *)
  let tmpdir = Filename.concat (Filename.temp_dir "" "") "apollo-devices-test" in
  (try Unix.mkdir tmpdir 0o755 with Unix.Unix_error _ -> ());
  let path = Filename.concat tmpdir "devices.sun" in
  (try Sys.remove path with Sys_error _ -> ());
  let entry =
    {
      Registry_parser.name = "kitchen_bulb";
      driver = "kasa";
      address = Some "10.88.111.62";
      device_id = None;
      port = None;
      settle_ms = 800;
    }
  in
  check "save_atomic succeeds on missing file"
    (match Sun_devices.save_atomic path [ entry ] with Ok () -> true | Error _ -> false);
  let loaded = Sun_devices.load path in
  check "load round-trips saved entry"
    (loaded.errors = []
     && (match loaded.entries with
         | [ e ] -> e.name = "kitchen_bulb" && e.settle_ms = 800
         | _ -> false));
  check "to_device_infos maps id to endpoint"
    (match
       Sun_devices.to_device_infos
         {
           Sun_devices.entries =
             [
               {
                 Registry_parser.name = "d";
                 driver = "hue";
                 address = None;
                 device_id = Some "bridge/room";
                 port = Some 80;
                 settle_ms = 5;
               };
             ];
           errors = [];
         }
     with
     | [ i ] ->
         i.endpoint = Some (Sun_parser.Ast.Id "bridge/room")
         && i.port = Some 80 && i.settle_ms = 5
     | _ -> false);
  (* corruption guard: malformed existing file + save_atomic -> Error,
     bytes unchanged *)
  let bad_path = Filename.concat tmpdir "bad-devices.sun" in
  Out_channel.with_open_text bad_path (fun oc ->
      Out_channel.output_string oc "@bogus thing\n");
  let before = In_channel.with_open_text bad_path In_channel.input_all in
  let result = Sun_devices.save_atomic bad_path [ entry ] in
  let after = In_channel.with_open_text bad_path In_channel.input_all in
  check "save_atomic refuses malformed file and leaves it unchanged"
    ((match result with Error _ -> true | Ok () -> false) && before = after);
  check "load of missing file is empty"
    ((Sun_devices.load (Filename.concat tmpdir "nope.sun")).entries = []);
  (try Sys.remove path with Sys_error _ -> ());
  (try Sys.remove bad_path with Sys_error _ -> ());
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
