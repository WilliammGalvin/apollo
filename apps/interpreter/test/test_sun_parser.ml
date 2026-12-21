(* Plain-assert parser tests (repo test style). Exits non-zero on failure.
   Never runs devices: parsing (and checker, where noted) only. *)

open Sun_parser
open Ast

let check_ctx : Sun_check.context =
  {
    Sun_check.drivers =
      [
        {
          Sun_check.name = "debug";
          endpoint_kind = "none";
          default_port = None;
          capabilities =
            [
              { Sun_check.id = "power"; args = [ (0, 1) ]; settle_ms = 0 };
              {
                Sun_check.id = "brightness";
                args = [ (0, 100) ];
                settle_ms = 0;
              };
              {
                Sun_check.id = "hsv";
                args = [ (0, 360); (0, 100); (0, 100) ];
                settle_ms = 0;
              };
              {
                Sun_check.id = "color_temp";
                args = [ (1800, 10000) ];
                settle_ms = 0;
              };
            ];
        };
      ];
    devices = [];
  }

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok - %s\n%!" name
  else (
    incr failures;
    Printf.printf "FAIL - %s\n%!" name)

let parse src =
  try
    let next_token = Sun_lexer.Lexer.tokenize ~fname:"test.sun" src in
    let prog =
      MenhirLib.Convert.Simplified.traditional2revised Parser.program
        next_token
    in
    Ok prog
  with
  | Parser.Error -> Error "parse error"
  | Failure msg -> Error msg

let parse_ok name src =
  match parse src with
  | Ok prog ->
      Printf.printf "ok - %s parses\n%!" name;
      Some prog
  | Error e ->
      incr failures;
      Printf.printf "FAIL - %s should parse (%s)\n%!" name e;
      None

let parse_err name src =
  match parse src with
  | Error _ -> Printf.printf "ok - %s rejected\n%!" name
  | Ok _ ->
      incr failures;
      Printf.printf "FAIL - %s should be rejected\n%!" name

let device_a = "@device A using \"debug\"\n"
let device_b = "@device B using \"debug\"\n"

let () =
  (* named colour parses (plan Task 4 Step 1) *)
  (match
     parse_ok "named colour"
       (device_a ^ "@color red = rgb 255 0 0\nstart:\n  A hsv red\n")
   with
  | Some prog ->
      check "one colour declared with rgb components"
        (match prog.colours with
        | [ c ] -> c.name = "red" && c.r = 255 && c.g = 0 && c.b = 0
        | _ -> false);
      check "hsv command references named colour"
        (match prog.main with
        | [ DeviceHsv (t, HsvNamed c) ] -> t.name = "A" && c.name = "red"
        | _ -> false)
  | None -> ());

  (* loop inf parses (plan Task 4 Step 1); parse only, never executed *)
  (match
     parse_ok "loop inf"
       (device_a ^ "start:\n  loop inf:\n    A on\n")
   with
  | Some prog ->
      check "loop inf is Loop None"
        (match prog.main with
        | [ Loop (None, [ DeviceOn t ], _) ] -> t.name = "A"
        | _ -> false)
  | None -> ());

  (* parallel block: each top-level statement is a branch *)
  (match
     parse_ok "parallel parses"
       (device_a ^ device_b
       ^ "start:\n  parallel:\n    A on\n    B off\n")
   with
  | Some prog ->
      check "parallel branches shape"
        (match prog.main with
        | [ Parallel ([ DeviceOn ta; DeviceOff tb ], _) ] ->
            ta.name = "A" && tb.name = "B"
        | _ -> false);
      check "parallel program passes checker"
        (Sun_check.check_program check_ctx prog = [])
  | None -> ());
  parse_err "parallel body must be non-empty"
    (device_a ^ "start:\n  parallel:\n  A on\n");
  (* loop inf inside a branch parses and is not rejected by the checker *)
  (match
     parse_ok "loop inf inside parallel"
       (device_a
       ^ "start:\n  parallel:\n    loop inf:\n      A on\n    A off\n")
   with
  | Some prog ->
      check "loop inf in branch accepted by checker"
        (Sun_check.check_program check_ctx prog = [])
  | None -> ());

  (* finite loop followed by a dedented statement (indent separator) *)
  (match
     parse_ok "loop 3 then dedented stmt"
       (device_a ^ "start:\n  loop 3:\n    A brightness 50\n  A off\n")
   with
  | Some prog ->
      check "finite loop body and following stmt"
        (match prog.main with
        | [ Loop (Some (3, _), [ DeviceBrightness (t, (50, _)) ], _);
            DeviceOff t2 ] ->
            t.name = "A" && t2.name = "A"
        | _ -> false)
  | None -> ());

  (* nested finite loop *)
  (match
     parse_ok "nested loops"
       (device_a
       ^ "start:\n  loop 2:\n    loop 4:\n      A on\n    A off\n  A on\n")
   with
  | Some prog ->
      check "nested loop shape"
        (match prog.main with
        | [ Loop (Some (2, _), [ Loop (Some (4, _), _, _); DeviceOff _ ], _);
            DeviceOn _ ] ->
            true
        | _ -> false)
  | None -> ());

  (* bare wait rejected (plan Task 4 Step 1) *)
  parse_err "bare wait" (device_a ^ "start:\n  wait 5\n");

  (* durations normalized to milliseconds *)
  (match
     parse_ok "duration units"
       (device_a ^ "start:\n  wait 500ms\n  wait 5s\n  wait 1m\n  wait 0s\n")
   with
  | Some prog ->
      check "durations in ms"
        (match prog.main with
        | [ Wait (500, _); Wait (5000, _); Wait (60000, _); Wait (0, _) ] ->
            true
        | _ -> false)
  | None -> ());

  (* declarations in any order; @group parses *)
  (match
     parse_ok "group declaration any order"
       ("@group all = [A, B]\n" ^ device_b ^ device_a
       ^ "@color warm = rgb 255 180 80\nstart:\n  all on\n  A hsv warm\n")
   with
  | Some prog ->
      check "group members"
        (match prog.groups with
        | [ g ] ->
            g.name = "all" && List.map fst g.members = [ "A"; "B" ]
        | _ -> false);
      check "group target + named colour in body"
        (match prog.main with
        | [ DeviceOn t; DeviceHsv (_, HsvNamed c) ] ->
            t.name = "all" && c.name = "warm"
        | _ -> false);
      check "parsed program passes checker"
        (Sun_check.check_program check_ctx prog = [])
  | None -> ());

  (* numeric hsv, temp, log, % comment *)
  (match
     parse_ok "numeric hsv/temp/log/comment"
       (device_a
       ^ "% a comment\nstart:\n  A hsv 120 100 100\n  A temp 2700\n"
       ^ "  log \"hello\"\n")
   with
  | Some prog ->
      check "numeric statements"
        (match prog.main with
        | [ DeviceHsv (_, HsvNumeric { h = (120, _); s = (100, _); v = (100, _) });
            DeviceTemp (_, (2700, _));
            Log ("hello", _) ] ->
            true
        | _ -> false)
  | None -> ());

  (* Q6 clean break: # directives and main: are old syntax (plan Tasks 3-4) *)
  parse_err "hash directive"
    "#device A [ \"127.0.0.1\", 9999, \"debug\" ]\nstart:\n  A on\n";
  parse_err "main entry"
    (device_a ^ "main:\n  A on\n");

  (* Q4 owner decision: Python-style tabs (tabsize 8) indent blocks *)
  ignore
    (parse_ok "tab-indented block" (device_a ^ "start:\n\tA on\n"));
  ignore
    (parse_ok "tab-indented loop body"
       (device_a ^ "start:\n  loop 1:\n\tA on\n  A off\n"));

  (* Q5 owner decision: backslash escapes, single-line strings *)
  (match
     parse_ok "string escapes"
       (device_a ^ "start:\n  log \"a\\\"b\\\\c\\nd\"\n")
   with
  | Some prog ->
      check "escapes are decoded"
        (match prog.main with [ Log ("a\"b\\c\nd", _) ] -> true | _ -> false)
  | None -> ());
  parse_err "multiline string"
    (device_a ^ "start:\n  log \"a\nb\"\n");
  parse_err "invalid string escape"
    (device_a ^ "start:\n  log \"a\\qb\"\n");

  (* unrecognized characters are lexer errors (no skipped '-'/negative) *)
  parse_err "unexpected character" (device_a ^ "start:\n  A brightness -50\n");
  parse_err "semicolon" (device_a ^ "start:\n  A on;\n");

  (* Q7 owner decision: duration overflow is rejected *)
  parse_err "overflowing duration"
    (device_a ^ "start:\n  wait 99999999999999999999999s\n");

  (* checker integration: unknown colour fails before any device contact *)
  (match
     parse_ok "unknown colour parses syntactically"
       (device_a ^ "start:\n  A hsv nope\n")
   with
  | Some prog ->
      check "checker rejects unknown colour"
        (Sun_check.check_program check_ctx prog <> [])
  | None -> ());

  (* registered + inline device forms (registry plan Task 2) *)
  (match
     parse_ok "registered device" "@device kitchen\nstart:\n  kitchen on\n"
   with
   | Some prog ->
       check "registered device ref"
         (match prog.devices with
          | [ d ] -> d.ref_ = Registered "kitchen" && d.settle_ms = None
          | _ -> false)
   | None -> ());
  (match
     parse_ok "inline device" "@device A using \"debug\"\nstart:\n  A on\n"
   with
   | Some prog ->
       check "inline device ref"
         (match prog.devices with
          | [ d ] ->
              d.ref_
              = Inline { driver = "debug"; endpoint = None; port = None }
          | _ -> false)
   | None -> ());
  (match
     parse_ok "inline device with address/port/settle/id"
       "@device A using \"kasa\" address \"10.0.0.1\" port 9999 settle 800ms\n\
        @device B using \"hue\" id \"bridge/room\"\nstart:\n  A on\n  B off\n"
   with
   | Some prog ->
       check "inline options"
         (match prog.devices with
          | [ a; b ] ->
              a.settle_ms = Some 800
              && (match a.ref_ with
                  | Inline { endpoint = Some (Address "10.0.0.1"); port = Some 9999; _ } ->
                      true
                  | _ -> false)
              && (match b.ref_ with
                  | Inline { endpoint = Some (Id "bridge/room"); _ } -> true
                  | _ -> false)
          | _ -> false)
   | None -> ());
  parse_err "array device form rejected"
    "@device A [ \"127.0.0.1\", 9999, \"debug\" ]\nstart:\n  A on\n";

  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
