(** [sun-lsp] server core: document store + method dispatch.

    MVP (plan Task 10): [initialize], [shutdown]/[exit],
    [textDocument/didOpen|didChange|didClose] with full-text sync, and
    [textDocument/publishDiagnostics] from the shared Sun frontend
    ([Sun_lexer] -> parser -> [Sun_check.check_program]). No FFI/eval
    dependency: this library links only the frontend libraries.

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

let diagnostic_json range message =
  obj
    [
      ("range", range);
      ("severity", Num "1"); (* 1 = Error *)
      ("message", Str message);
      ("source", Str "sun");
    ]

(** Diagnostics for [text]: checker diagnostics, or one parse-error
    diagnostic at the fallback range. *)
let diagnostics_for_text uri text =
  let prog =
    try
      let next_token = Sun_lexer.Lexer.tokenize ~fname:uri text in
      Ok
        (MenhirLib.Convert.Simplified.traditional2revised
           Sun_parser.Parser.program next_token)
    with
    | Sun_parser.Parser.Error -> Error "parse error"
    | Failure msg -> Error ("parse error: " ^ msg)
  in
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
      List.map
        (fun (d : Sun_check.diagnostic) ->
          diagnostic_json (lsp_range d.range) d.message)
        (Sun_check.check_program program)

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

let text_document field_name params =
  match field "textDocument" params with
  | Some td -> field field_name td
  | None -> None

let uri_of params =
  match text_document "uri" params with Some (Str u) -> Some u | _ -> None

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
let rec handle t msg =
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
                  obj [ ("textDocumentSync", Num "1") (* Full *) ] );
                ( "serverInfo",
                  obj [ ("name", Str "sun-lsp"); ("version", Str "0.1.0") ] );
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

(** Stdio loop: read framed messages until [exit] or EOF. EOF (e.g. the
    manual printf smoke pipe closing stdin) terminates with 0; the
    [exit] notification itself follows the LSP convention above. *)
let run ic oc =
  let server = create () in
  let rec loop () =
    match Protocol.read_message ic with
    | None -> 0
    | Some payload -> (
        let msg =
          try Protocol.parse_json payload
          with Failure _ -> Protocol.Obj []
        in
        let responses, exit_code = handle server msg in
        List.iter
          (fun r -> Protocol.write_message oc (Protocol.to_string r))
          responses;
        match exit_code with Some code -> code | None -> loop ())
  in
  loop ()
