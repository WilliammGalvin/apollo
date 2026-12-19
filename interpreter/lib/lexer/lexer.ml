open Sun_parser

let digit = [%sedlex.regexp? '0' .. '9']
let alpha = [%sedlex.regexp? 'a' .. 'z' | 'A' .. 'Z' | '_']
let alnum = [%sedlex.regexp? digit | alpha | '.']

(* Keywords are matched case-insensitively; identifier case is preserved
   (Q3: preserve identifier case + case-insensitive keywords). *)
let keyword_or_ident word =
  match String.lowercase_ascii word with
  | "device" -> Parser.DEVICE
  | "main" -> Parser.MAIN
  | "log" -> Parser.LOG
  | "wait" -> Parser.WAIT
  | "on" -> Parser.ON
  | "off" -> Parser.OFF
  | "brightness" -> Parser.BRIGHTNESS
  | "hsv" -> Parser.HSV
  | "temp" -> Parser.TEMP
  | _ -> Parser.IDENT word

let read_string buf =
  let b = Buffer.create 64 in
  let rec loop () =
    match%sedlex buf with
    | '"' -> Buffer.contents b
    | any ->
        ignore any;
        Buffer.add_string b (Sedlexing.Utf8.lexeme buf);
        loop ()
    | _ -> failwith "Unterminated string"
  in
  loop ()

let rec skip_comment buf =
  match%sedlex buf with '\n' -> () | any -> ignore any; skip_comment buf | _ -> ()

let measure_indent buf =
  let count = ref 0 in
  let rec loop () =
    match%sedlex buf with
    | ' ' ->
        incr count;
        loop ()
    | _ -> !count
  in
  loop ()

(** Convert a byte offset in [src] to (1-based line, 0-based col).
    Re-exported from [Sun_parser.Ast] for LSP position conversion. *)
let line_col_of_offset src off = Ast.line_col_of_offset src off

let tokenize ?(fname = "") src =
  let buf = Sedlexing.Utf8.from_string src in
  let tokens = Queue.create () in
  let indent_stack = ref [ 0 ] in
  (* Real positions: the (start, end) [Lexing.position] pair of the lexeme
     most recently matched. Synthetic tokens (NEWLINE/INDENT/DEDENT/EOF)
     reuse the current lexeme's positions. *)
  let here () =
    let s, e = Sedlexing.lexing_positions buf in
    ({ s with pos_fname = fname }, { e with pos_fname = fname })
  in
  let emit tok =
    let s, e = here () in
    Queue.add (tok, s, e) tokens
  in
  let emit_with s tok =
    (* [s] was captured before a multi-step lexeme (a string); the end is
       the current position. *)
    let _, e = here () in
    Queue.add (tok, { s with pos_fname = fname }, { e with pos_fname = fname })
      tokens
  in
  let rec line_start () =
    match%sedlex buf with
    | eof ->
        List.iter (fun i -> if i > 0 then emit Parser.DEDENT) !indent_stack;
        emit Parser.EOF
    | '\n' -> line_start ()
    | '%' ->
        skip_comment buf;
        line_start ()
    | _ ->
        Sedlexing.rollback buf;
        let indent = measure_indent buf in
        let current = List.hd !indent_stack in
        (if indent > current then (
           indent_stack := indent :: !indent_stack;
           emit Parser.NEWLINE;
           emit Parser.INDENT)
         else
           let rec dedent () =
             match !indent_stack with
             | top :: _ when top > indent ->
                 indent_stack := List.tl !indent_stack;
                 emit Parser.DEDENT;
                 dedent ()
             | _ -> ()
           in
           if indent < current then (
             emit Parser.NEWLINE;
             dedent ())
           else emit Parser.NEWLINE);
        token buf
  and token buf =
    match%sedlex buf with
    | Plus ' ' -> token buf
    | '#' ->
        emit Parser.HASH;
        token buf
    | '[' ->
        emit Parser.LBRACKET;
        token buf
    | ']' ->
        emit Parser.RBRACKET;
        token buf
    | ',' ->
        emit Parser.COMMA;
        token buf
    | ':' ->
        emit Parser.COLON;
        token buf
    | '%' ->
        skip_comment buf;
        line_start ()
    | '"' ->
        let start, _ = here () in
        let s = read_string buf in
        emit_with start (Parser.STRING s);
        token buf
    | Plus digit, 's' ->
        let lexeme = Sedlexing.Utf8.lexeme buf in
        let n =
          int_of_string (String.sub lexeme 0 (String.length lexeme - 1))
        in
        emit (Parser.DURATION n);
        token buf
    | Plus digit ->
        let n = int_of_string (Sedlexing.Utf8.lexeme buf) in
        emit (Parser.INT n);
        token buf
    | Plus alnum ->
        let word = Sedlexing.Utf8.lexeme buf in
        emit (keyword_or_ident word);
        token buf
    | '\n' -> line_start ()
    | eof ->
        List.iter (fun i -> if i > 0 then emit Parser.DEDENT) !indent_stack;
        emit Parser.EOF
    | _ -> token buf
  in
  line_start ();
  let token_list = Queue.to_seq tokens |> List.of_seq in
  let pos = ref 0 in
  let next_token () =
    if !pos >= List.length token_list then
      (Parser.EOF, Lexing.dummy_pos, Lexing.dummy_pos)
    else
      let tok = List.nth token_list !pos in
      incr pos;
      tok
  in
  next_token
