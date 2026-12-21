open Sun_parser

let digit = [%sedlex.regexp? '0' .. '9']
let alpha = [%sedlex.regexp? 'a' .. 'z' | 'A' .. 'Z' | '_']
let alnum = [%sedlex.regexp? digit | alpha | '.' | '-']

(* Keywords are matched case-insensitively; identifier case is preserved
   (Q3: preserve identifier case + case-insensitive keywords). *)
let keyword_or_ident word =
  match String.lowercase_ascii word with
  | "device" -> Parser.DEVICE
  | "color" -> Parser.COLOR
  | "group" -> Parser.GROUP
  | "start" -> Parser.START
  | "loop" -> Parser.LOOP
  | "parallel" -> Parser.PARALLEL
  | "inf" -> Parser.INF
  | "rgb" -> Parser.RGB
  | "log" -> Parser.LOG
  | "wait" -> Parser.WAIT
  | "on" -> Parser.ON
  | "off" -> Parser.OFF
  | "brightness" -> Parser.BRIGHTNESS
  | "hsv" -> Parser.HSV
  | "temp" -> Parser.TEMP
  | "using" -> Parser.USING
  | "address" -> Parser.ADDRESS
  | "id" -> Parser.ID
  | "port" -> Parser.PORT
  | "settle" -> Parser.SETTLE
  | _ -> Parser.IDENT word

let read_string buf =
  let b = Buffer.create 64 in
  let rec loop () =
    match%sedlex buf with
    | '"' -> Buffer.contents b
    (* Q5 (owner decision): backslash escapes for quote, backslash, n, t
       and r; any other escaped character is an error. Single-line. *)
    | '\\', '"' -> Buffer.add_char b '"'; loop ()
    | '\\', '\\' -> Buffer.add_char b '\\'; loop ()
    | '\\', 'n' -> Buffer.add_char b '\n'; loop ()
    | '\\', 't' -> Buffer.add_char b '\t'; loop ()
    | '\\', 'r' -> Buffer.add_char b '\r'; loop ()
    | '\\', any ->
        failwith
          (Printf.sprintf "Invalid escape in string: \\%s"
             (Sedlexing.Utf8.lexeme buf))
    | '\n' -> failwith "Unterminated string"
    | any ->
        Buffer.add_string b (Sedlexing.Utf8.lexeme buf);
        loop ()
    | _ -> failwith "Unterminated string"
  in
  loop ()

let rec skip_comment buf =
  match%sedlex buf with '\n' -> () | any -> skip_comment buf | _ -> ()

let measure_indent buf =
  let count = ref 0 in
  let rec loop () =
    match%sedlex buf with
    | ' ' ->
        incr count;
        loop ()
    (* Q4 (owner decision): Python-style tabs — a tab advances to the next
       multiple-of-8 column for indentation measurement. *)
    | '\t' ->
        count := (( !count / 8) + 1) * 8;
        loop ()
    | _ -> !count
  in
  loop ()

(** Convert a byte offset in [src] to (1-based line, 0-based col).
    Re-exported from [Sun_parser.Ast] for LSP position conversion. *)
let line_col_of_offset src off = Ast.line_col_of_offset src off

let tokenize ?(fname = "") src =
  let buf = Sedlexing.Utf8.from_string src in
  Sedlexing.set_filename buf fname;
  let tokens = Queue.create () in
  let indent_stack = ref [ 0 ] in
  (* Real positions: the (start, end) [Lexing.position] pair of the lexeme
     most recently matched (with [pos_fname] set via [set_filename]).
     Synthetic tokens (NEWLINE/INDENT/DEDENT/EOF) reuse the current
     lexeme's positions. *)
  let here () : Lexing.position * Lexing.position =
    Sedlexing.lexing_positions buf
  in
  let emit tok =
    let s, e = here () in
    Queue.add (tok, s, e) tokens
  in
  let emit_with s tok =
    (* [s] was captured before a multi-step lexeme (a string); the end is
       the current position. *)
    let _, e = here () in
    Queue.add (tok, s, e) tokens
  in
  let rec line_start () =
    match%sedlex buf with
    | eof ->
        List.iter (fun i -> if i > 0 then emit Parser.DEDENT) !indent_stack;
        emit Parser.EOF
    | '\n' -> line_start ()
    | '\r', '\n' -> line_start ()
    | '%' ->
        skip_comment buf;
        line_start ()
    (* Blank and comment-only lines never affect indentation, whatever
       indent they carry (spec: blank lines are ignored everywhere). *)
    | Plus (' ' | '\t'), '%' ->
        skip_comment buf;
        line_start ()
    | Plus (' ' | '\t'), ('\n' | '\r') -> line_start ()
    | Plus (' ' | '\t'), eof ->
        List.iter (fun i -> if i > 0 then emit Parser.DEDENT) !indent_stack;
        emit Parser.EOF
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
             (* DEDENTs before the NEWLINE: a loop production consumes its
                DEDENT, then the enclosing block's separator consumes this
                NEWLINE before the next statement. *)
             dedent ();
             emit Parser.NEWLINE)
           else emit Parser.NEWLINE);
        token buf
  and token buf =
    match%sedlex buf with
    | Plus ' ' -> token buf
    | '\t' -> token buf (* whitespace between tokens *)
    | '\r' -> token buf (* tolerate CRLF line endings *)
    | '@' ->
        emit Parser.AT;
        token buf
    | '=' ->
        emit Parser.EQ;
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
    | Plus digit, 'm', 's' ->
        let lexeme = Sedlexing.Utf8.lexeme buf in
        let n =
          try
            int_of_string (String.sub lexeme 0 (String.length lexeme - 2))
          with Failure _ -> failwith "Duration out of range"
        in
        (* Durations are normalized to milliseconds. *)
        emit (Parser.DURATION n);
        token buf
    | Plus digit, 's' ->
        let lexeme = Sedlexing.Utf8.lexeme buf in
        let n =
          try int_of_string (String.sub lexeme 0 (String.length lexeme - 1))
          with Failure _ -> failwith "Duration out of range"
        in
        (* Q7 (owner decision): reject overflow only — no fixed cap. *)
        if n > max_int / 1000 then failwith "Duration out of range";
        emit (Parser.DURATION (n * 1000));
        token buf
    | Plus digit, 'm' ->
        let lexeme = Sedlexing.Utf8.lexeme buf in
        let n =
          try int_of_string (String.sub lexeme 0 (String.length lexeme - 1))
          with Failure _ -> failwith "Duration out of range"
        in
        if n > max_int / 60000 then failwith "Duration out of range";
        emit (Parser.DURATION (n * 60000));
        token buf
    | Plus digit ->
        let n =
          try int_of_string (Sedlexing.Utf8.lexeme buf)
          with Failure _ -> failwith "Integer literal out of range"
        in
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
    | any ->
        (* Owner decision: an unrecognized character is a lexer error
           (no negative literals, no old-syntax '#' directives). The [_]
           wildcard matches the empty string and would loop forever here,
           so consumption must go through [any]. *)
        failwith
          (Printf.sprintf "Unexpected character %S"
             (Sedlexing.Utf8.lexeme buf))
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
