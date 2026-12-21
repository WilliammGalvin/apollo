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

let find_up rel =
  let rec search depth dir =
    if depth < 0 then None
    else
      let candidate = Filename.concat dir rel in
      if Sys.file_exists candidate then Some candidate
      else
        let parent = Filename.dirname dir in
        if String.equal parent dir then None else search (depth - 1) parent
  in
  search 8 (Sys.getcwd ())

let copy_file src dst =
  let data = In_channel.with_open_bin src In_channel.input_all in
  Out_channel.with_open_bin dst (fun oc -> Out_channel.output_string oc data)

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
  "@device A using \"debug\"\nstart:\n  A hsv nope\n"

let good_src =
  "@device A using \"debug\"\nstart:\n  A on\n"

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

let pos_params line character =
  obj
    [
      ("textDocument", obj [ ("uri", str uri) ]);
      ("position", obj [ ("line", num line); ("character", num character) ]);
    ]

let feature_src =
  "@device A using \"debug\"\n\
   @color warm = rgb 255 180 80\n\
   @color red = rgb 255 0 0\n\
   @group all = [A]\n\
   start:\n\
   \  all on\n\
   \  A hsv red\n\
   \  A hsv warm\n"

(** Substring of [haystack] from [start_needle] up to [end_needle]
    (or end of string). Lets checks pin a response by request id. *)
let slice_between haystack start_needle end_needle =
  let find_from haystack needle from =
    let n = String.length needle and h = String.length haystack in
    let rec loop i =
      if i + n > h then None
      else if i >= from && String.sub haystack i n = needle then Some i
      else loop (i + 1)
    in
    loop from
  in
  match find_from haystack start_needle 0 with
  | None -> ""
  | Some s -> (
      let after = s + String.length start_needle in
      match (match end_needle with Some e -> find_from haystack e after | None -> None) with
      | Some e -> String.sub haystack s (e - s)
      | None -> String.sub haystack s (String.length haystack - s))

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
        request 10 "sun/unknownThing" (obj []);
        request 3 "shutdown" Protocol.Null;
        notification "exit" Protocol.Null;
      ]
  in
  check "second transcript exits 0" (code2 = 0);
  check "parse error publishes a diagnostic"
    (contains out2 "publishDiagnostics"
    && contains out2 "parse error");
  check "hover without a position returns null, not method-not-found"
    (let s = slice_between out2 "\"id\":9" (Some "\"id\":10") in
     contains s "\"result\":null");
  check "unknown method gets -32601"
    (contains out2 "\"code\":-32601");

  (* --- EOF without exit still terminates (manual printf smoke pipe) --- *)
  let code3, out3 =
    run_transcript [ request 1 "initialize" (obj []) ]
  in
  check "EOF terminates and initialize was answered"
    (code3 = 0 && contains out3 "\"id\":1");

  (* --- Transcript: hover / definition / completion / documentSymbol --- *)
  let code4, out4 =
    run_transcript
      [
        request 1 "initialize" (obj []);
        did_open feature_src;
        (* colour use "red" on line 6 (0-based), character 9 *)
        request 11 "textDocument/hover" (pos_params 6 9);
        request 12 "textDocument/definition" (pos_params 6 9);
        (* device use "A" on line 6, character 2 *)
        request 13 "textDocument/hover" (pos_params 6 2);
        request 14 "textDocument/definition" (pos_params 6 2);
        (* group use "all" on line 5, character 3 *)
        request 15 "textDocument/hover" (pos_params 5 4);
        request 16 "textDocument/definition" (pos_params 5 4);
        (* completion right after "@" on line 0 *)
        request 17 "textDocument/completion" (pos_params 0 1);
        (* completion after "A hsv " on line 7 *)
        request 18 "textDocument/completion" (pos_params 7 8);
        (* completion at statement start on line 6 *)
        request 19 "textDocument/completion" (pos_params 6 3);
        request 20 "textDocument/documentSymbol"
          (obj [ ("textDocument", obj [ ("uri", str uri) ]) ]);
        (* hover on whitespace: null, not an error *)
        request 21 "textDocument/hover" (pos_params 6 0);
        request 3 "shutdown" Protocol.Null;
        notification "exit" Protocol.Null;
      ]
  in
  let section id next =
    slice_between out4 (Printf.sprintf "\"id\":%d" id)
      (match next with Some n -> Some (Printf.sprintf "\"id\":%d" n) | None -> None)
  in
  check "feature transcript exits 0" (code4 = 0);
  check "initialize advertises hover/completion/definition/documentSymbol"
    (contains out4 "\"hoverProvider\":true"
     && contains out4 "\"definitionProvider\":true"
     && contains out4 "\"documentSymbolProvider\":true"
     && contains out4 "\"completionProvider\"");
  check "hover on colour use shows rgb and approx hsv"
    (let s = section 11 (Some 12) in
     contains s "rgb(255,0,0)" && contains s "hsv(0,100,100)");
  check "definition on colour use jumps to @color declaration"
    (let s = section 12 (Some 13) in
     contains s "\"uri\":\"file:///test.sun\""
     && contains s "\"start\":{\"line\":2,\"character\":7}");
  check "hover on device use shows via driver"
    (let s = section 13 (Some 14) in
     contains s "via debug");
  check "definition on device use jumps to @device declaration"
    (let s = section 14 (Some 15) in
     contains s "\"start\":{\"line\":0,\"character\":8}");
  check "hover on group use lists its members"
    (let s = section 15 (Some 16) in
     contains s "all" && contains s "A");
  check "definition on group use jumps to @group declaration"
    (let s = section 16 (Some 17) in
     contains s "\"start\":{\"line\":3,\"character\":7}");
  check "completion after '@' offers directives"
    (let s = section 17 (Some 18) in
     contains s "\"label\":\"@device\""
     && contains s "\"label\":\"@color\""
     && contains s "\"label\":\"@group\"");
  check "completion after 'hsv' offers declared colours"
    (let s = section 18 (Some 19) in
     contains s "\"label\":\"red\"" && contains s "\"label\":\"warm\"");
  check "completion at statement start offers devices and groups"
    (let s = section 19 (Some 20) in
     contains s "\"label\":\"A\"" && contains s "\"label\":\"all\"");
  check "documentSymbol lists declarations with kinds"
    (let s = section 20 (Some 21) in
     contains s "\"name\":\"A\""
     && contains s "\"name\":\"warm\""
     && contains s "\"name\":\"red\""
     && contains s "\"name\":\"all\""
     && contains s "\"kind\":");
  check "hover on whitespace returns null"
    (let s = section 21 None in
     contains s "\"result\":null");

  (* --- Shared context: valid plugin checks clean despite a broken
         sibling folder; using the broken driver errors naming it --- *)
  let ptmp =
    Filename.concat (Filename.temp_dir "" "") "apollo-lsp-ctx-test"
  in
  let pfake = Filename.concat ptmp "fakeplug" in
  let pbroken = Filename.concat ptmp "brokenplug" in
  (try Unix.mkdir ptmp 0o755 with Unix.Unix_error _ -> ());
  (try Unix.mkdir pfake 0o755 with Unix.Unix_error _ -> ());
  (try Unix.mkdir pbroken 0o755 with Unix.Unix_error _ -> ());
  Out_channel.with_open_text
    (Filename.concat pfake "driver.sun")
    (fun oc ->
      Out_channel.output_string oc
        "@driver fakeplug\n@plugin \"libapollo_fakeplug.so\"\n@abi 1\n\
         @endpoint none\n@threading serial\n@capability power 0 1 settle 0ms\n\
         @capability flaky 0 1 settle 0ms\n@capability gate100 0 1 settle 100ms\n\
         @capability gate800 0 1 settle 800ms\n@capability blocker 0 1 settle 0ms\n");
  (match find_up "build/test-fixtures/libapollo_fakeplug.so" with
   | Some src ->
       copy_file src (Filename.concat pfake "libapollo_fakeplug.so")
   | None -> ());
  Out_channel.with_open_text
    (Filename.concat pbroken "driver.sun")
    (fun oc -> Out_channel.output_string oc "@bogus x\n");
  Unix.putenv "APOLLO_PLUGIN_PATH" ptmp;
  let _code5, out5 =
    run_transcript
      [
        request 1 "initialize" (obj []);
        did_open "@device A using \"fakeplug\"\nstart:\n  A on\n";
        did_change "@device A using \"brokenplug\"\nstart:\n  A on\n";
        did_close;
        request 3 "shutdown" Protocol.Null;
        notification "exit" Protocol.Null;
      ]
  in
  check "program using valid fakeplug checks clean despite broken folder"
    (count_occurrences out5 "\"diagnostics\":[]" >= 1
     && not (contains out5 "unknown driver 'fakeplug'"));
  check "program using broken driver errors naming it"
    (contains out5 "brokenplug");

  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
