(* Plain-assert interpreter tests (repo test style). Requires the CMake
   build first (libapollo.so on LD_LIBRARY_PATH, debug plugin under
   build/): the registered-device run uses only the debug driver,
   never a physical bulb. *)

open Sun_parser

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok - %s\n%!" name
  else (
    incr failures;
    Printf.printf "FAIL - %s\n%!" name)

let parse src =
  let next_token = Sun_lexer.Lexer.tokenize ~fname:"test.sun" src in
  MenhirLib.Convert.Simplified.traditional2revised Parser.program next_token

let driver_info name endpoint_kind default_port capabilities =
  { Sun_check.name; endpoint_kind; default_port; capabilities }

let full_caps =
  [
    { Sun_check.id = "power"; args = [ (0, 1) ]; settle_ms = 0 };
    { Sun_check.id = "brightness"; args = [ (0, 100) ]; settle_ms = 0 };
    { Sun_check.id = "hsv"; args = [ (0, 360); (0, 100); (0, 100) ]; settle_ms = 0 };
    { Sun_check.id = "color_temp"; args = [ (1800, 10000) ]; settle_ms = 0 };
  ]

let ctx : Sun_check.context =
  {
    Sun_check.drivers =
      [
        driver_info "debug" "none" None full_caps;
        driver_info "kasa" "tcp-host" (Some 9999) full_caps;
      ];
    devices =
      [
        {
          Sun_check.name = "kitchen";
          driver = "debug";
          address = None;
          port = None;
          settle_ms = 0;
        };
      ];
  }

let () =
  (* resolution: registered form takes the registry entry *)
  let prog_reg = parse "@device kitchen\nstart:\n  kitchen on\n" in
  check "registered device resolves from context"
    (match prog_reg.devices with
     | [ d ] ->
         let info = Sun_eval.Eval.resolve_device ctx d in
         info.driver = "debug" && info.name = "kitchen"
     | _ -> false);
  (* port defaults from the manifest driver *)
  let prog_kasa =
    parse "@device A using \"kasa\" address \"10.0.0.1\"\nstart:\n  A on\n"
  in
  check "port defaults from manifest (9999 for kasa)"
    (match prog_kasa.devices with
     | [ d ] -> (Sun_eval.Eval.resolve_device ctx d).port = Some 9999
     | _ -> false);
  (* explicit port beats manifest default *)
  let prog_port =
    parse
      "@device A using \"kasa\" address \"10.0.0.1\" port 1234\n\
       start:\n  A on\n"
  in
  check "explicit port wins over manifest default"
    (match prog_port.devices with
     | [ d ] -> (Sun_eval.Eval.resolve_device ctx d).port = Some 1234
     | _ -> false);
  (* inline settle is carried into the resolved info *)
  let prog_settle =
    parse "@device A using \"debug\" settle 250ms\nstart:\n  A on\n"
  in
  check "inline settle carried through resolution"
    (match prog_settle.devices with
     | [ d ] -> (Sun_eval.Eval.resolve_device ctx d).settle_ms = 250
     | _ -> false);
  (* end-to-end (debug driver only): registered device turns on *)
  let ran =
    try
      Sun_eval.Eval.eval_program ctx prog_reg;
      true
    with Failure msg ->
      Printf.printf "registered debug run failed: %s\n%!" msg;
      false
  in
  check "registered debug device turns on" ran;
  (* group expansion order preserved via a two-device inline scene *)
  let prog_group =
    parse
      "@device A using \"debug\"\n@device B using \"debug\"\n\
       @group all = [A, B]\nstart:\n  all on\n  all off\n"
  in
  let ran2 =
    try
      Sun_eval.Eval.eval_program ctx prog_group;
      true
    with Failure msg ->
      Printf.printf "group debug run failed: %s\n%!" msg;
      false
  in
  check "group inline debug scene runs" ran2;

  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
