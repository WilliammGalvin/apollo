(** [sun-lsp] server core: document store + method dispatch.

    MVP (plan Task 10): [initialize], [shutdown]/[exit],
    [textDocument/didOpen|didChange|didClose] with full-text sync, and
    [textDocument/publishDiagnostics] from the shared Sun frontend
    ([Sun_lexer] -> parser -> [Sun_check.check_program]). No FFI/eval
    dependency: this library links only the frontend libraries.

    Task 11 adds [textDocument/hover], [textDocument/completion],
    [textDocument/definition] and [textDocument/documentSymbol],
    resolved against the ranged AST (declaration and use ranges).

    Parse errors become a single diagnostic. The menhir [Error]
    exception carries no token range in the current frontend, so parse
    errors fall back to line 1 col 0 (0-based 0,0) -- tracked debt
    from the plan, to revisit when the parser reports a range. *)

open Protocol

let obj fields = Obj fields

let notification method_ params =
  obj [ ("jsonrpc", Str "2.0"); ("method", Str method_); ("params", params) ]

type t = {
  docs : (string, string) Hashtbl.t; (* uri -> full text *)
  shutdown_received : bool ref;
}

let create () =
  { docs = Hashtbl.create 16; shutdown_received = ref false }

let lsp_range (r : Sun_parser.Ast.range) =
  let line n = max 0 (n - 1) in
  obj
    [
      ("start", obj [ ("line", Num (string_of_int (line r.start_line)));
                      ("character", Num (string_of_int r.start_col)) ]);
      ("end", obj [ ("line", Num (string_of_int (line r.end_line)));
                    ("character", Num (string_of_int r.end_col)) ]);
    ]

(* LSP positions are UTF-16 code units; AST ranges are byte columns.
   Convert per line, decoding UTF-8. *)
let utf8_step s i =
  let b = Char.code s.[i] in
  if b < 0x80 then (1, 1)
  else if b >= 0xf0 then (4, 2)
  else if b >= 0xe0 then (3, 1)
  else if b >= 0xc0 then (2, 1)
  else (1, 1)

let utf16_units_of_byte_col line byte_col =
  let n = min byte_col (String.length line) in
  let rec loop i acc =
    if i >= n then acc
    else
      let step, units = utf8_step line i in
      loop (min n (i + step)) (acc + units)
  in
  loop 0 0

let byte_col_of_utf16_units line units =
  let n = String.length line in
  let rec loop i acc =
    if acc >= units || i >= n then i
    else
      let step, u = utf8_step line i in
      loop (min n (i + step)) (acc + u)
  in
  loop 0 0

let line_text_at text line0 =
  let lines = String.split_on_char '\n' text in
  if line0 >= 0 && line0 < List.length lines then List.nth lines line0 else ""

let lsp_range_in text (r : Sun_parser.Ast.range) =
  let line n = max 0 (n - 1) in
  let col line1 byte_col =
    utf16_units_of_byte_col (line_text_at text (line1 - 1)) byte_col
  in
  obj
    [
      ("start", obj [ ("line", Num (string_of_int (line r.start_line)));
                      ("character", Num (string_of_int (col r.start_line r.start_col))) ]);
      ("end", obj [ ("line", Num (string_of_int (line r.end_line)));
                    ("character", Num (string_of_int (col r.end_line r.end_col))) ]);
    ]

let byte_position_in text line1 utf16_col =
  byte_col_of_utf16_units (line_text_at text (line1 - 1)) utf16_col

let diagnostic_json range message =
  obj
    [
      ("range", range);
      ("severity", Num "1"); (* 1 = Error *)
      ("message", Str message);
      ("source", Str "sun");
    ]

let parse_program uri text =
  try
    let next_token = Sun_lexer.Lexer.tokenize ~fname:uri text in
    Ok
      (MenhirLib.Convert.Simplified.traditional2revised
         Sun_parser.Parser.program next_token)
  with
  | Sun_parser.Parser.Error -> Error "parse error"
  | Failure msg -> Error ("parse error: " ^ msg)

(** Diagnostics for [text]: checker diagnostics, or one parse-error
    diagnostic at the fallback range. *)
let diagnostics_for_text uri text =
  let prog = parse_program uri text in
  match prog with
  | Error message ->
      let fallback =
        {
          Sun_parser.Ast.file = uri;
          start_line = 1;
          start_col = 0;
          end_line = 1;
          end_col = 0;
        }
      in
      [ diagnostic_json (lsp_range fallback) message ]
  | Ok program ->
      (* Same context builder as [apollo run]: discovery plus runtime
         descriptor revalidation, so the editor rejects exactly what
         the interpreter rejects. Discovery errors surface here too. *)
      let ctx0, plugins, _disc_errs =
        Sun_plugins.load_context_with_plugins ()
      in
      let ctx = Sun_plugins.filter_runtime_mismatches ctx0 plugins in
      (* Unrelated broken plugin folders do not fail this pass: the
         checker itself names a driver the program actually uses. *)
      List.map
        (fun (d : Sun_check.diagnostic) ->
          diagnostic_json (lsp_range_in text d.range) d.message)
        (Sun_check.check_program ctx program)

let text_document field_name params =
  match field "textDocument" params with
  | Some td -> field field_name td
  | None -> None

let uri_of params =
  match text_document "uri" params with Some (Str u) -> Some u | _ -> None

(* --- Task 11: hover / definition / completion / documentSymbol --- *)

type occurrence = {
  occ_range : Sun_parser.Ast.range;
  hover_text : string;
  decl_range : Sun_parser.Ast.range;
}

let em_dash = "\xe2\x80\x94"
let approx = "\xe2\x89\x88"

let device_hover (d : Sun_parser.Ast.device) =
  match d.ref_ with
  | Sun_parser.Ast.Inline { driver; endpoint; port } -> (
      let settle_s =
        match d.settle_ms with
        | Some ms -> Printf.sprintf ", settle %dms" ms
        | None -> ""
      in
      match endpoint with
      | Some (Sun_parser.Ast.Address addr) ->
          let port_s =
            match port with Some p -> string_of_int p | None -> "default"
          in
          Printf.sprintf "%s %s %s:%s via %s%s" d.name em_dash addr port_s
            driver settle_s
      | Some (Sun_parser.Ast.Id id) ->
          Printf.sprintf "%s %s id %s via %s%s" d.name em_dash id driver
            settle_s
      | None -> Printf.sprintf "%s %s via %s%s" d.name em_dash driver settle_s)
  | Sun_parser.Ast.Registered n ->
      Printf.sprintf "%s %s registered device '%s'" d.name em_dash n

let colour_hover (c : Sun_parser.Ast.colour) =
  let h, s, v = Sun_color.rgb_to_hsv (c.r, c.g, c.b) in
  Printf.sprintf "%s %s rgb(%d,%d,%d) %s hsv(%d,%d,%d)" c.name em_dash c.r
    c.g c.b approx h s v

let group_hover (g : Sun_parser.Ast.group) =
  Printf.sprintf "%s %s group [%s]" g.name em_dash
    (String.concat ", " (List.map fst g.members))

(** Every name token in the program (declaration names and uses) with
    its hover text and the range of its declaration. *)
let occurrences (prog : Sun_parser.Ast.program) =
  let find_device name =
    List.find_opt (fun (d : Sun_parser.Ast.device) -> d.name = name) prog.devices
  in
  let find_colour name =
    List.find_opt (fun (c : Sun_parser.Ast.colour) -> c.name = name) prog.colours
  in
  let find_group name =
    List.find_opt (fun (g : Sun_parser.Ast.group) -> g.name = name) prog.groups
  in
  let device_occ range d =
    { occ_range = range; hover_text = device_hover d; decl_range = d.name_range }
  in
  let colour_occ range c =
    { occ_range = range; hover_text = colour_hover c; decl_range = c.name_range }
  in
  let group_occ range g =
    { occ_range = range; hover_text = group_hover g; decl_range = g.name_range }
  in
  let decl_occs =
    List.map (fun (d : Sun_parser.Ast.device) -> device_occ d.name_range d) prog.devices
    @ List.map (fun (c : Sun_parser.Ast.colour) -> colour_occ c.name_range c) prog.colours
    @ List.map (fun (g : Sun_parser.Ast.group) -> group_occ g.name_range g) prog.groups
  in
  let member_occs =
    List.concat_map
      (fun (g : Sun_parser.Ast.group) ->
        List.filter_map
          (fun (name, range) ->
            Option.map (device_occ range) (find_device name))
          g.members)
      prog.groups
  in
  let target_occ (t : Sun_parser.Ast.target) =
    match find_device t.name with
    | Some d -> Some (device_occ t.range d)
    | None -> Option.map (group_occ t.range) (find_group t.name)
  in
  let rec block_occs (block : Sun_parser.Ast.block) =
    List.concat_map expr_occs block
  and expr_occs = function
    | Sun_parser.Ast.Log _ | Sun_parser.Ast.Wait _ -> []
    | Sun_parser.Ast.DeviceOn t
    | Sun_parser.Ast.DeviceOff t
    | Sun_parser.Ast.DeviceBrightness (t, _)
    | Sun_parser.Ast.DeviceTemp (t, _) ->
        Option.to_list (target_occ t)
    | Sun_parser.Ast.DeviceHsv (t, arg) ->
        let target = Option.to_list (target_occ t) in
        let colour =
          match arg with
          | Sun_parser.Ast.HsvNamed c ->
              Option.to_list (Option.map (colour_occ c.range) (find_colour c.name))
          | Sun_parser.Ast.HsvNumeric _ -> []
        in
        target @ colour
    | Sun_parser.Ast.Loop (_, body, _) -> block_occs body
    | Sun_parser.Ast.Parallel (branches, _) -> List.concat_map expr_occs branches
  in
  decl_occs @ member_occs @ block_occs prog.main

let position_of params =
  match field "position" params with
  | Some pos -> (
      match (field "line" pos, field "character" pos) with
      | Some (Num l), Some (Num c) -> (
          match (int_of_string_opt l, int_of_string_opt c) with
          | Some l, Some c -> Some (l + 1, c)
          | _ -> None)
      | _ -> None)
  | None -> None

let range_contains (r : Sun_parser.Ast.range) (line, col) =
  let after_start =
    r.start_line < line || (r.start_line = line && r.start_col <= col)
  in
  let before_end = line < r.end_line || (line = r.end_line && col <= r.end_col) in
  after_start && before_end

let occurrence_at prog line col =
  List.find_opt (fun o -> range_contains o.occ_range (line, col)) (occurrences prog)

let doc_program t uri =
  match Hashtbl.find_opt t.docs uri with
  | Some text -> (match parse_program uri text with Ok p -> Some (p, text) | Error _ -> None)
  | None -> None

let hover_result t params =
  match (uri_of params, position_of params) with
  | Some uri, Some (line, col) -> (
      match doc_program t uri with
      | Some (prog, text) -> (
          let byte_col = byte_position_in text line col in
          match occurrence_at prog line byte_col with
          | Some occ ->
              obj
                [
                  ( "contents",
                    obj [ ("kind", Str "plaintext"); ("value", Str occ.hover_text) ] );
                  ("range", lsp_range_in text occ.occ_range);
                ]
          | None -> Null)
      | None -> Null)
  | _ -> Null

let definition_result t params =
  match (uri_of params, position_of params) with
  | Some uri, Some (line, col) -> (
      match doc_program t uri with
      | Some (prog, text) -> (
          let byte_col = byte_position_in text line col in
          match occurrence_at prog line byte_col with
          | Some occ ->
              obj [ ("uri", Str uri); ("range", lsp_range_in text occ.decl_range) ]
          | None -> Null)
      | None -> Null)
  | _ -> Null

(* SymbolKind: Variable=13, Constant=14, Array=18. *)
let document_symbols text prog =
  let open Sun_parser.Ast in
  let device_sym (d : device) =
    obj
      [
        ("name", Str d.name);
        ("kind", Num "13");
        ("detail", Str (device_hover d));
        ("range", lsp_range_in text d.range);
        ("selectionRange", lsp_range_in text d.name_range);
      ]
  in
  let colour_sym (c : colour) =
    obj
      [
        ("name", Str c.name);
        ("kind", Num "14");
        ("detail", Str (colour_hover c));
        ("range", lsp_range_in text c.range);
        ("selectionRange", lsp_range_in text c.name_range);
      ]
  in
  let group_sym (g : group) =
    obj
      [
        ("name", Str g.name);
        ("kind", Num "18");
        ("detail", Str (group_hover g));
        ("range", lsp_range_in text g.range);
        ("selectionRange", lsp_range_in text g.name_range);
      ]
  in
  let key (r : range) = (r.start_line, r.start_col) in
  let entries =
    List.map (fun (d : device) -> (key d.range, device_sym d)) prog.devices
    @ List.map (fun (c : colour) -> (key c.range, colour_sym c)) prog.colours
    @ List.map (fun (g : group) -> (key g.range, group_sym g)) prog.groups
  in
  (* Declarations are already in source order per kind; a stable sort by
     declaration start interleaves the kinds as written. *)
  List.map snd (List.stable_sort (fun a b -> compare (fst a) (fst b)) entries)

let document_symbol_result t params =
  match uri_of params with
  | Some uri -> (
      match doc_program t uri with
      | Some (prog, text) -> Arr (document_symbols text prog)
      | None -> Arr [])
  | None -> Arr []

(* CompletionItemKind: Variable=6, Keyword=14, Color=16. *)
let completion_item label kind detail =
  obj [ ("label", Str label); ("kind", Num (string_of_int kind)); ("detail", Str detail) ]

let directive_items =
  [
    completion_item "@device" 14 "device declaration: @device Name, or @device Name using \"driver\" [address \"host\" | id \"...\"] [port N] [settle D]";
    completion_item "@color" 14 "colour declaration: @color name = rgb r g b";
    completion_item "@group" 14 "group declaration: @group name = [A, B]";
  ]

let keyword_items labels =
  List.map (fun l -> completion_item l 14 ("Sun keyword: " ^ l)) labels

let word_items (prog : Sun_parser.Ast.program) =
  let device_items =
    List.map
      (fun (d : Sun_parser.Ast.device) -> completion_item d.name 6 (device_hover d))
      prog.devices
  in
  let group_items =
    List.map
      (fun (g : Sun_parser.Ast.group) -> completion_item g.name 6 (group_hover g))
      prog.groups
  in
  let colour_items =
    List.map
      (fun (c : Sun_parser.Ast.colour) -> completion_item c.name 16 (colour_hover c))
      prog.colours
  in
  (device_items, group_items, colour_items)

let split_words s =
  String.split_on_char ' '
    (String.map (fun c -> if c = '\t' then ' ' else c) s)
  |> List.filter (fun w -> w <> "")
  |> List.map String.trim

let completions_at prog_opt text (line0, col0_utf16) =
  let lines = String.split_on_char '\n' text in
  let line_text =
    if line0 >= 0 && line0 < List.length lines then List.nth lines line0 else ""
  in
  let col0 = byte_col_of_utf16_units line_text (max 0 col0_utf16) in
  let prefix_len = min col0 (String.length line_text) in
  let prefix = String.sub line_text 0 prefix_len in
  let trimmed = String.trim prefix in
  let has_open_bracket =
    match String.index_from_opt prefix 0 '[' with
    | Some i -> not (String.contains (String.sub prefix (i + 1) (String.length prefix - i - 1)) ']')
    | None -> false
  in
  let in_start_block =
    let rec find li = function
      | [] -> false
      | l :: _ when String.lowercase_ascii (String.trim l) = "start:" ->
          line0 > li
      | _ :: rest -> find (li + 1) rest
    in
    find 0 lines
  in
  let device_items, group_items, colour_items =
    match prog_opt with
    | Some prog -> word_items prog
    | None -> ([], [], [])
  in
  let toks =
    split_words trimmed |> List.map String.lowercase_ascii
  in
  let ends_with_space =
    prefix_len > 0 && (prefix.[prefix_len - 1] = ' ' || prefix.[prefix_len - 1] = '\t')
  in
  let after_hsv =
    match List.rev toks with
    | "hsv" :: _ when ends_with_space -> true
    | _ :: "hsv" :: _ -> true
    | _ -> false
  in
  let items =
    if trimmed <> "" && trimmed.[0] = '@' then directive_items
    else if has_open_bracket then device_items
    else if not in_start_block then directive_items
    else if after_hsv then colour_items
    else
      match toks with
      | [] ->
          device_items @ group_items
          @ keyword_items [ "wait"; "log"; "loop"; "parallel" ]
      | [ _ ] ->
          (* Statement start: a partial target name, or a keyword. *)
          device_items @ group_items
          @ keyword_items [ "wait"; "log"; "loop"; "parallel" ]
      | "wait" :: _ -> keyword_items [ "500ms"; "0s"; "1m" ]
      | "loop" :: _ -> keyword_items [ "inf"; "3" ]
      | "log" :: _ -> []
      | "parallel" :: _ -> device_items @ group_items
      | _uncertain_target :: _ ->
          keyword_items [ "on"; "off"; "brightness"; "hsv"; "temp" ]
  in
  Arr items

let completion_result t params =
  match (uri_of params, position_of params) with
  | Some uri, Some (line, col) -> (
      match Hashtbl.find_opt t.docs uri with
      | Some text ->
          let prog_opt =
            match parse_program uri text with Ok p -> Some p | Error _ -> None
          in
          completions_at prog_opt text (line - 1, col)
      | None -> Arr [])
  | _ -> Arr []

let publish_diagnostics uri text =
  notification "textDocument/publishDiagnostics"
    (obj
       [
         ("uri", Str uri);
         ("diagnostics", Arr (diagnostics_for_text uri text));
       ])

let response id result =
  obj [ ("jsonrpc", Str "2.0"); ("id", id); ("result", result) ]

let error_response id code message =
  obj
    [
      ("jsonrpc", Str "2.0");
      ("id", id);
      ("error", obj [ ("code", Num (string_of_int code));
                      ("message", Str message) ]);
    ]

let text_of params =
  match text_document "text" params with Some (Str t) -> Some t | _ -> None

let changed_text_of params =
  match field "contentChanges" params with
  | Some (Arr changes) ->
      (* Full sync: the last change carries the whole document. *)
      let rec last_text = function
        | [] -> None
        | [ change ] -> (
            match field "text" change with Some (Str t) -> Some t | _ -> None)
        | _ :: rest -> last_text rest
      in
      last_text changes
  | _ -> None

(** Handle one decoded message. Returns [(responses, exit_code)] where
    [exit_code] is [Some n] only for the [exit] notification. *)
let rec handle_inner t msg =
  let id = field "id" msg in
  let method_ =
    match field "method" msg with Some (Str m) -> Some m | _ -> None
  in
  match method_ with
  | None -> ([], None) (* a response from the client; ignore *)
  | Some "exit" -> ([], Some (if !(t.shutdown_received) then 0 else 1))
  | Some method_ when !(t.shutdown_received) -> (
      match id with
      | Some id ->
          ([ error_response id (-32600) "Invalid Request: server shut down" ],
           None)
      | None -> ([], None))
  | Some "initialize" -> (
      match id with
      | Some id ->
          let result =
            obj
              [
                ( "capabilities",
                  obj
                    [
                      ("textDocumentSync", Num "1") (* Full *);
                      ("hoverProvider", Bool true);
                      ( "completionProvider",
                        obj [ ("triggerCharacters", Arr [ Str "@" ]) ] );
                      ("definitionProvider", Bool true);
                      ("documentSymbolProvider", Bool true);
                    ] );
                ( "serverInfo",
                  obj [ ("name", Str "sun-lsp"); ("version", Str "1.0.0-beta.1") ] );
              ]
          in
          ([ response id result ], None)
      | None -> ([], None))
  | Some "initialized" -> ([], None)
  | Some "shutdown" -> (
      t.shutdown_received := true;
      match id with
      | Some id -> ([ response id Null ], None)
      | None -> ([], None))
  | Some "textDocument/didOpen" -> (
      match (uri_of (msg_params msg), text_of (msg_params msg)) with
      | Some uri, Some text ->
          Hashtbl.replace t.docs uri text;
          ([ publish_diagnostics uri text ], None)
      | _ -> ([], None))
  | Some "textDocument/didChange" -> (
      match (uri_of (msg_params msg), changed_text_of (msg_params msg)) with
      | Some uri, Some text ->
          Hashtbl.replace t.docs uri text;
          ([ publish_diagnostics uri text ], None)
      | _ -> ([], None))
  | Some "textDocument/hover" -> (
      match id with
      | Some id -> ([ response id (hover_result t (msg_params msg)) ], None)
      | None -> ([], None))
  | Some "textDocument/completion" -> (
      match id with
      | Some id -> ([ response id (completion_result t (msg_params msg)) ], None)
      | None -> ([], None))
  | Some "textDocument/definition" -> (
      match id with
      | Some id -> ([ response id (definition_result t (msg_params msg)) ], None)
      | None -> ([], None))
  | Some "textDocument/documentSymbol" -> (
      match id with
      | Some id ->
          ([ response id (document_symbol_result t (msg_params msg)) ], None)
      | None -> ([], None))
  | Some "textDocument/didClose" -> (
      match uri_of (msg_params msg) with
      | Some uri ->
          Hashtbl.remove t.docs uri;
          let clear =
            notification "textDocument/publishDiagnostics"
              (obj [ ("uri", Str uri); ("diagnostics", Arr []) ])
          in
          ([ clear ], None)
      | None -> ([], None))
  | Some method_ -> (
      match id with
      | Some id ->
          ([ error_response id (-32601) ("Method not found: " ^ method_) ],
           None)
      | None -> ([], None))

and msg_params msg =
  (* [params] defaults to an empty object when absent/null. *)
  match field "params" msg with Some (Obj _ as p) -> p | _ -> Obj []

(** Dispatch guard: a handler fault (e.g. an unhandled AST form in
    hover/definition) becomes a JSON-RPC internal error, never a
    dead server process. *)
let handle t msg =
  try handle_inner t msg with exn ->
    let message = Printexc.to_string exn in
    (match field "id" msg with
    | Some id ->
        ([ error_response id (-32603) ("Internal error: " ^ message) ], None)
    | None -> ([], None))

(** Stdio loop: read framed messages until [exit] or EOF. EOF (e.g. the
    manual printf smoke pipe closing stdin) terminates with 0; the
    [exit] notification itself follows the LSP convention above. *)
let run ic oc =
  let server = create () in
  let rec loop () =
    let payload_opt =
      try Protocol.read_message ic with
      | Failure msg ->
          Printf.eprintf "sun-lsp: framing error: %s\n%!" msg;
          exit 1
      | End_of_file ->
          Printf.eprintf "sun-lsp: truncated message at EOF\n%!";
          exit 1
    in
    match payload_opt with
    | None -> 0
    | Some payload -> (
        let msg_opt =
          try Some (Protocol.parse_json payload) with Failure _ -> None
        in
        match msg_opt with
        | None ->
            Protocol.write_message oc
              (Protocol.to_string
                 (error_response Null (-32700) "Parse error"));
            loop ()
        | Some msg ->
            let responses, exit_code = handle server msg in
        List.iter
          (fun r -> Protocol.write_message oc (Protocol.to_string r))
          responses;
        match exit_code with Some code -> code | None -> loop ())
  in
  loop ()
