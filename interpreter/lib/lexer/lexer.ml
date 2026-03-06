open Sun_parser

let digit = [%sedlex.regexp? '0' .. '9']
let alpha = [%sedlex.regexp? 'a' .. 'z' | 'A' .. 'Z' | '_']
let alnum = [%sedlex.regexp? digit | alpha | '.']

let keyword_or_ident = function
  | "device" -> Parser.DEVICE
  | "main" -> Parser.MAIN
  | "log" -> Parser.LOG
  | "wait" -> Parser.WAIT
  | "on" -> Parser.ON
  | "off" -> Parser.OFF
  | "brightness" -> Parser.BRIGHTNESS
  | "hsv" -> Parser.HSV
  | "temp" -> Parser.TEMP
  | s -> Parser.IDENT s

let read_string buf =
  let b = Buffer.create 64 in
  let rec loop () =
    match%sedlex buf with
    | '"' -> Buffer.contents b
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
    | _ -> !count
  in
  loop ()

let tokenize src =
  let buf = Sedlexing.Utf8.from_string src in
  let tokens = Queue.create () in
  let indent_stack = ref [ 0 ] in
  let emit tok = Queue.add tok tokens in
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
        let s = read_string buf in
        emit (Parser.STRING s);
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
        emit (keyword_or_ident (String.lowercase_ascii word));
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
      (tok, Lexing.dummy_pos, Lexing.dummy_pos)
  in
  next_token

