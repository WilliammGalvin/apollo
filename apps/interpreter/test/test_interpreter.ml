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
        driver_info "simulated_plug" "none" None
          [ { Sun_check.id = "power"; args = [ (0, 1) ]; settle_ms = 0 } ];
      ];
    devices =
      [
        {
          Sun_check.name = "kitchen";
          driver = "debug";
          endpoint = None;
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

  (* --- scheduler timing via simulated plug ($SIMPLUG_LOG timestamps) --- *)
  let read_entries path =
    let ic = open_in path in
    let rec collect acc =
      match In_channel.input_line ic with
      | None -> List.rev acc
      | Some line ->
          let sp = String.index line ' ' in
          let ts = Int64.of_string (String.sub line 0 sp) in
          let rest = String.sub line (sp + 1) (String.length line - sp - 1) in
          collect ((ts, rest) :: acc)
    in
    let entries = collect [] in
    close_in ic;
    entries
  in
  let with_log f =
    let path, oc = Filename.open_temp_file "simplug-log-" ".log" in
    close_out oc;
    Unix.putenv "SIMPLUG_LOG" path;
    (try f path with e ->
      (try Sys.remove path with Sys_error _ -> ());
      raise e);
    let entries = read_entries path in
    (try Sys.remove path with Sys_error _ -> ());
    entries
  in
  (* settle gate: device settle 30ms spaces sequential commands *)
  let prog_settle_gate =
    parse
      "@device P using \"simulated_plug\" settle 30ms\n\
       start:\n  P on\n  P off\n"
  in
  let entries =
    with_log (fun _path ->
        Sun_eval.Eval.eval_program ctx prog_settle_gate;
        _path)
  in
  check "settle gate spaces sequential commands >=30ms"
    (match entries with
    | [ (t1, _); (t2, _) ] -> Int64.sub t2 t1 >= 30L
    | _ -> false);
  check "settle gate log lines are power on then off"
    (match entries with
    | [ (_, l1); (_, l2) ] ->
        (try ignore (String.index l1 'n'); true with Not_found -> false)
        && (try ignore (String.index l2 'f'); true with Not_found -> false)
    | _ -> false);
  (* parallel branches overlap: PB fires immediately while PA's branch
     waits 40ms -- sequential eval would bunch both at ~40ms *)
  let prog_parallel =
    parse
      "@device PA using \"simulated_plug\"\n\
       @device PB using \"simulated_plug\"\n\
       start:\n  parallel:\n    loop 1:\n      wait 40ms\n      PA on\n    PB on\n"
  in
  let entries2 =
    with_log (fun _path ->
        Sun_eval.Eval.eval_program ctx prog_parallel;
        _path)
  in
  check "parallel branches overlap (gap >=30ms between commands)"
    (match entries2 with
    | [ (t1, _); (t2, _) ] -> Int64.sub t2 t1 >= 30L
    | _ -> false);
  (* parallel smoke on the debug driver *)
  let prog_par_debug =
    parse
      "@device A using \"debug\"\n@device B using \"debug\"\n\
       start:\n  parallel:\n    A on\n    B off\n  A off\n"
  in
  let ran3 =
    try
      Sun_eval.Eval.eval_program ctx prog_par_debug;
      true
    with Failure msg ->
      Printf.printf "parallel debug run failed: %s\n%!" msg;
      false
  in
  check "parallel debug scene runs" ran3;

  (* interrupt: loop inf branches stop promptly on Eval.interrupt *)
  let prog_inf =
    parse
      "@device P using \"simulated_plug\"\n\
       start:\n  parallel:\n    loop inf:\n      P on\n      wait 10ms\n    loop inf:\n      P off\n      wait 10ms\n"
  in
  (let outcome : string ref = ref "pending" in
   let finished = Atomic.make false in
   let _ = Unix.putenv "SIMPLUG_LOG" (Filename.temp_file "simplug-int-" ".log") in
   let th =
     Thread.create
       (fun () ->
         (try
            Sun_eval.Eval.eval_program ctx prog_inf;
            outcome := "completed"
          with
          | Sun_eval.Eval.Interrupted -> outcome := "interrupted"
          | e -> outcome := "other: " ^ Printexc.to_string e);
         Atomic.set finished true)
       ()
   in
   ignore (Unix.select [] [] [] 0.1);
   let t0 = Unix.gettimeofday () in
   Sun_eval.Eval.interrupt ();
   let rec poll () =
     if Atomic.get finished then true
     else if Unix.gettimeofday () -. t0 > 1.0 then false
     else (
       ignore (Unix.select [] [] [] 0.01);
       poll ())
   in
   if not (poll ()) then (
     incr failures;
     Printf.printf "FAIL - interrupt did not stop loop inf within 1s\n%!";
     exit 1);
   Thread.join th;
   check "interrupt during loop inf raises Interrupted promptly"
     (!outcome = "interrupted");
   Printf.printf "interrupt latency %.3fs\n%!" (Unix.gettimeofday () -. t0));

  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
