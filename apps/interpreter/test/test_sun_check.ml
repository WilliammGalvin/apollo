(* Plain-assert test executable (repo's current test style: no alcove
   dependency). Exits non-zero if any check fails. *)

open Sun_parser
open Ast

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok - %s\n%!" name
  else (
    incr failures;
    Printf.printf "FAIL - %s\n%!" name)

let contains haystack needle =
  let n = String.length needle and h = String.length haystack in
  let rec loop i =
    if i + n > h then false
    else if String.sub haystack i n = needle then true
    else loop (i + 1)
  in
  if n = 0 then true else loop 0

let has_error prog substr =
  List.exists
    (fun (d : Sun_check.diagnostic) -> contains d.message substr)
    (Sun_check.check_program test_ctx prog)

let r line col : Ast.range =
  { file = "test.sun"; start_line = line; start_col = col;
    end_line = line; end_col = col + 1 }

let dev ?(port = 9999) ?(connector = "debug") name =
  {
    name;
    name_range = r 1 0;
    ref_ =
      Inline
        { driver = connector; address = Some "127.0.0.1"; port = Some port };
    driver_range = Some (r 1 30);
    settle_ms = None;
    range = r 1 0;
  }

let tgt name = { name; range = r 5 2 }

let base_prog main =
  {
    devices = [ dev "A"; dev "B" ];
    colours = [];
    groups = [];
    main;
    range = r 1 0;
  }

let full_caps : Sun_check.capability list =
  [
    { id = "power"; args = [ (0, 1) ]; settle_ms = 0 };
    { id = "brightness"; args = [ (0, 100) ]; settle_ms = 0 };
    { id = "hsv"; args = [ (0, 360); (0, 100); (0, 100) ]; settle_ms = 0 };
    { id = "color_temp"; args = [ (1800, 10000) ]; settle_ms = 0 };
  ]

let test_ctx : Sun_check.context =
  {
    drivers =
      [
        {
          Sun_check.name = "debug";
          endpoint_kind = "tcp-host";
          default_port = Some 9999;
          capabilities = full_caps;
        };
        {
          Sun_check.name = "kasa";
          endpoint_kind = "tcp-host";
          default_port = Some 9999;
          capabilities = full_caps;
        };
      ];
    devices = [];
  }

let () =
  (* valid program: no diagnostics *)
  let valid =
    {
      (base_prog
         [
           DeviceOn (tgt "A");
           DeviceBrightness (tgt "A", (50, r 6 15));
           DeviceHsv
             ( tgt "B",
               HsvNumeric
                 { h = (120, r 7 10); s = (100, r 7 14); v = (100, r 7 18) }
             );
           DeviceHsv (tgt "A", HsvNamed (tgt "warm"));
           DeviceTemp (tgt "all", (6700, r 8 10));
           Wait (0, r 9 7);
           Log ("hi", r 10 6);
           Loop (Some (3, r 11 6), [ DeviceOff (tgt "A") ], r 11 0);
         ]) with
      colours =
        [
          {
            name = "warm";
            name_range = r 2 8;
            r = 255; r_range = r 2 16;
            g = 180; g_range = r 2 20;
            b = 80; b_range = r 2 24;
            range = r 2 0;
          };
        ];
      groups =
        [
          {
            name = "all";
            name_range = r 3 8;
            members = [ ("A", r 3 14); ("B", r 3 17) ];
            range = r 3 0;
          };
        ];
    }
  in
  check "valid program has no errors" (Sun_check.check_program test_ctx valid = []);
  (* unknown colour is an error *)
  check "unknown colour is an error"
    (has_error
       (base_prog [ DeviceHsv (tgt "A", HsvNamed (tgt "nope")) ])
       "unknown colour 'nope'");
  (* out-of-range literals *)
  check "brightness 101 is an error"
    (has_error
       (base_prog [ DeviceBrightness (tgt "A", (101, r 5 15)) ])
       "out of range 0-100");
  (* Q1 owner decision: temperature must be 1800-10000 *)
  check "temperature 1799 is an error"
    (has_error
       (base_prog [ DeviceTemp (tgt "A", (1799, r 5 12)) ])
       "temperature 1799 out of range 1800-10000");
  check "temperature 10001 is an error"
    (has_error
       (base_prog [ DeviceTemp (tgt "A", (10001, r 5 12)) ])
       "temperature 10001 out of range 1800-10000");
  check "temperatures 1800 and 10000 are accepted"
    (not
       (has_error
          (base_prog [ DeviceTemp (tgt "A", (1800, r 5 12)) ])
          "out of range")
    && not
         (has_error
            (base_prog [ DeviceTemp (tgt "A", (10000, r 5 12)) ])
            "out of range"));
  check "hue 361 is an error"
    (has_error
       (base_prog
          [
            DeviceHsv
              ( tgt "A",
                HsvNumeric
                  { h = (361, r 5 10); s = (0, r 5 14); v = (0, r 5 16) } );
          ])
       "hue 361 out of range 0-360");
  check "saturation 101 is an error"
    (has_error
       (base_prog
          [
            DeviceHsv
              ( tgt "A",
                HsvNumeric
                  { h = (0, r 5 10); s = (101, r 5 14); v = (0, r 5 18) } );
          ])
       "saturation 101 out of range 0-100");
  (* duplicates *)
  check "duplicate device is an error"
    (has_error
       { (base_prog []) with devices = [ dev "A"; dev "A" ] }
       "duplicate device name 'A'");
  check "device/group share one namespace"
    (has_error
       {
         (base_prog []) with
         groups =
           [ { name = "A"; name_range = r 3 8; members = [ ("B", r 3 14) ]; range = r 3 0 } ];
       }
       "duplicate group name 'A'");
  check "duplicate colour is an error"
    (has_error
       {
         (base_prog []) with
         colours =
           [
             { name = "warm"; name_range = r 2 8; r = 1; r_range = r 2 0; g = 2; g_range = r 2 0; b = 3; b_range = r 2 0; range = r 2 0 };
             { name = "warm"; name_range = r 4 8; r = 1; r_range = r 4 0; g = 2; g_range = r 4 0; b = 3; b_range = r 4 0; range = r 4 0 };
           ];
       }
       "duplicate colour name 'warm'");
  (* unknown references *)
  check "unknown target is an error"
    (has_error (base_prog [ DeviceOn (tgt "Z") ]) "unknown device or group 'Z'");
  check "unknown group member is an error"
    (has_error
       {
         (base_prog []) with
         groups =
           [ { name = "all"; name_range = r 3 8; members = [ ("Z", r 3 14) ]; range = r 3 0 } ];
       }
       "unknown device 'Z' in group 'all'");
  check "unknown target inside loop body is an error"
    (has_error
       (base_prog [ Loop (Some (2, r 5 6), [ DeviceOff (tgt "Z") ], r 5 0) ])
       "unknown device or group 'Z'");
  (* declaration ranges *)
  check "port 0 is an error"
    (has_error
       { (base_prog []) with devices = [ dev ~port:0 "A" ] }
       "port 0 out of range 1-65535");
  check "port 65536 is an error"
    (has_error
       { (base_prog []) with devices = [ dev ~port:65536 "A" ] }
       "port 65536 out of range 1-65535");
  check "unknown driver is an error"
    (has_error
       { (base_prog []) with devices = [ dev ~connector:"nope" "A" ] }
       "unknown driver 'nope'");
  check "rgb component 256 is an error"
    (has_error
       {
         (base_prog []) with
         colours =
           [ { name = "warm"; name_range = r 2 8; r = 256; r_range = r 2 16; g = 0; g_range = r 2 0; b = 0; b_range = r 2 0; range = r 2 0 } ];
       }
       "red 256 out of range 0-255");
  (* diagnostics carry the offending node's range *)
  let brightness_diag =
    match Sun_check.check_program test_ctx
            (base_prog [ DeviceBrightness (tgt "A", (101, r 42 15)) ]) with
    | d :: _ -> Some d
    | [] -> None
  in
  check "diagnostic range is the literal's range"
    (match brightness_diag with
    | Some (d : Sun_check.diagnostic) ->
        d.range.start_line = 42 && d.range.start_col = 15
    | None -> false);
  (* capability-aware: temp/brightness on a power-only driver errors *)
  let plug_ctx : Sun_check.context =
    {
      drivers =
        [
          {
            Sun_check.name = "plugdrv";
            endpoint_kind = "tcp-host";
            default_port = Some 9999;
            capabilities = [ { id = "power"; args = [ (0, 1) ]; settle_ms = 0 } ];
          };
        ];
      devices = [];
    }
  in
  let plug_prog =
    {
      (base_prog [ DeviceBrightness (tgt "A", (50, r 5 15)) ]) with
      devices = [ dev ~connector:"plugdrv" "A" ];
    }
  in
  check "brightness on power-only driver is an error"
    (List.exists
       (fun (d : Sun_check.diagnostic) -> contains d.message "does not support")
       (Sun_check.check_program plug_ctx plug_prog));
  check "on is fine on power-only driver"
    (Sun_check.check_program plug_ctx
       {
         plug_prog with
         main = [ DeviceOn (tgt "A") ];
       }
     = []);
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
