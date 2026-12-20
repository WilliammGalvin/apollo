(** Sun scene-runner CLI: [sun <file.sun>].

    Missing/extra argument -> usage to stderr, exit 2. Parse errors and
    checker diagnostics -> stderr, exit 1, before any device is
    contacted. Runtime (native) failures -> stderr naming the device,
    exit 1. *)

let usage () =
  Printf.eprintf "Usage: sun <file.sun>\n%!";
  exit 2

let () =
  let file =
    match Sys.argv with
    | [| _; file |] -> file
    | _ -> usage ()
  in
  let src =
    try In_channel.with_open_text file In_channel.input_all with
    | Sys_error msg ->
        Printf.eprintf "%s\n%!" msg;
        exit 1
  in
  let program =
    try
      let next_token = Sun_lexer.Lexer.tokenize ~fname:file src in
      MenhirLib.Convert.Simplified.traditional2revised
        Sun_parser.Parser.program next_token
    with Sun_parser.Parser.Error ->
      Printf.eprintf "%s: parse error\n%!" file;
      exit 1
    | Failure msg ->
        (* Lexer errors: unterminated/invalid string, unexpected
           character, out-of-range literal. *)
        Printf.eprintf "%s: %s\n%!" file msg;
        exit 1
  in
  let discovery_ctx =
    Sun_plugins.to_context
      (fst (Sun_plugins.discover (Sun_plugins.default_plugin_dirs ())))
  in
  (match Sun_check.check_program discovery_ctx program with
  | [] -> ()
  | diags ->
      List.iter
        (fun (d : Sun_check.diagnostic) ->
          Printf.eprintf "%s:%d:%d: %s\n%!" d.range.file d.range.start_line
            d.range.start_col d.message)
        diags;
      exit 1);
  try Sun_eval.Eval.eval_program program with
  | Failure msg ->
      Printf.eprintf "%s\n%!" msg;
      exit 1
