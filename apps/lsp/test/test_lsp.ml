(* Plain-assert LSP transcript tests (repo test style). Feeds framed
   JSON-RPC messages through [Sun_lsp.Server.run] over temp files and
   asserts on the framed responses on stdout. No device is contacted:
   the server only parses/checks Sun source. *)

open Sun_lsp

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

let count_occurrences haystack needle =
  let n = String.length needle and h = String.length haystack in
  let rec loop i acc =
    if i + n > h then acc
    else if String.sub haystack i n = needle then loop (i + n) (acc + 1)
    else loop (i + 1) acc
  in
  if n = 0 then 0 else loop 0 0

let with_temp_files f =
  let in_path = Filename.temp_file "sun-lsp-in" ".bin" in
  let out_path = Filename.temp_file "sun-lsp-out" ".bin" in
  Fun.protect ~finally:(fun () ->
      (try Sys.remove in_path with Sys_error _ -> ());
      try Sys.remove out_path with Sys_error _ -> ())
    (fun () -> f in_path out_path)

let run_transcript payloads =
  with_temp_files (fun in_path out_path ->
      let oc = Out_channel.open_bin in_path in
      List.iter
        (fun p -> Protocol.write_message oc (Protocol.to_string p))
        payloads;
      Out_channel.close oc;
      let ic = In_channel.open_bin in_path in
      let oc = Out_channel.open_bin out_path in
      let code =
        try Sun_lsp.Server.run ic oc
        with exn ->
          Out_channel.close oc;
          In_channel.close ic;
          raise exn
      in
      Out_channel.close oc;
      In_channel.close ic;
      let output = In_channel.with_open_bin out_path In_channel.input_all in
      (code, output))

let obj fields = Protocol.Obj fields
let str s = Protocol.Str s
let num n = Protocol.Num (string_of_int n)

let request id method_ params =
  obj
    [
      ("jsonrpc", str "2.0");
      ("id", num id);
      ("method", str method_);
      ("params", params);
    ]

let notification method_ params =
  obj [ ("jsonrpc", str "2.0"); ("method", str method_); ("params", params) ]

let uri = "file:///test.sun"

let bad_src =
  "@device A [ \"127.0.0.1\", 9999, \"debug\" ]\nstart:\n  A hsv nope\n"

let good_src =
  "@device A [ \"127.0.0.1\", 9999, \"debug\" ]\nstart:\n  A on\n"

let did_open text =
  notification "textDocument/didOpen"
    (obj
       [
         ( "textDocument",
           obj
             [
               ("uri", str uri);
               ("languageId", str "sun");
               ("version", num 1);
               ("text", str text);
             ] );
       ])

let did_change text =
  notification "textDocument/didChange"
    (obj
       [
         ("textDocument", obj [ ("uri", str uri); ("version", num 2) ]);
         ("contentChanges", Protocol.Arr [ obj [ ("text", str text) ] ]);
       ])

let did_close =
  notification "textDocument/didClose"
    (obj [ ("textDocument", obj [ ("uri", str uri) ]) ])

let () =
  (* --- Protocol JSON round-trip (std-lib hand-rolled, no yojson dep) --- *)
  let sample =
    obj
      [
        ("s", str "a\"b\\c\nd\te");
        ("n", num 42);
        ("arr", Protocol.Arr [ Protocol.Null; Protocol.Bool true ]);
      ]
  in
  check "JSON encode escapes quotes/backslash/controls"
    (contains (Protocol.to_string sample) "\\\"")
  ;
  (match Protocol.parse_json (Protocol.to_string sample) with
  | Protocol.Obj _ as parsed ->
      check "JSON round-trip preserves string"
        (Protocol.field "s" parsed = Some (str "a\"b\\c\nd\te"))
  | _ -> check "JSON round-trip preserves string" false);
  check "JSON parser decodes \\n and \\u escapes"
    (match
       Protocol.parse_json {|{"t":"a\nb☀"}|}
     with
     | Protocol.Obj _ as p ->
         Protocol.field "t" p = Some (str "a\nb\xe2\x98\x80")
     | _ -> false);
  check "JSON parser rejects garbage"
    (try
       ignore (Protocol.parse_json "{not json");
       false
     with Failure _ -> true);

  (* --- Transcript: initialize / didOpen(unknown colour) / didChange(fixed)
         / didClose / shutdown / exit --- *)
  let code, out =
    run_transcript
      [
        request 1 "initialize" (obj []);
        notification "initialized" (obj []);
        did_open bad_src;
        did_change good_src;
        did_close;
        request 2 "shutdown" Protocol.Null;
        notification "exit" Protocol.Null;
      ]
  in
  check "exit after shutdown exits 0" (code = 0);
  check "initialize replies with full-sync capability"
    (contains out "\"textDocumentSync\":1");
  check "initialize reply carries request id 1"
    (contains out "\"id\":1");
  check "didOpen with unknown colour publishes sun diagnostic"
    (contains out "unknown colour");
  check "diagnostic carries source sun and severity 1"
    (contains out "\"source\":\"sun\"" && contains out "\"severity\":1");
  check "diagnostic range is 0-based (line 2 for line 3 of source)"
    (contains out "\"line\":2");
  check "three publishDiagnostics (open, change, close)"
    (count_occurrences out "publishDiagnostics" = 3);
  check "didChange to valid source clears diagnostics"
    (count_occurrences out "\"diagnostics\":[]" >= 2);
  check "shutdown replies null result with id 2"
    (contains out "\"id\":2" && contains out "\"result\":null");

  (* --- Transcript: parse error becomes a diagnostic; unknown method --- *)
  let code2, out2 =
    run_transcript
      [
        request 1 "initialize" (obj []);
        did_open "start:\n  A on\nwait 5\n";
        request 9 "textDocument/hover" (obj []);
        request 3 "shutdown" Protocol.Null;
        notification "exit" Protocol.Null;
      ]
  in
  check "second transcript exits 0" (code2 = 0);
  check "parse error publishes a diagnostic"
    (contains out2 "publishDiagnostics"
    && contains out2 "parse error");
  check "unknown method gets -32601"
    (contains out2 "\"code\":-32601");

  (* --- EOF without exit still terminates (manual printf smoke pipe) --- *)
  let code3, out3 =
    run_transcript [ request 1 "initialize" (obj []) ]
  in
  check "EOF terminates and initialize was answered"
    (code3 = 0 && contains out3 "\"id\":1");

  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
