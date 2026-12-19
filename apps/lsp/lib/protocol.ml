(** Hand-rolled stdio JSON-RPC framing and minimal JSON for [sun-lsp].

    Plan Task 10 decision gate default: hand-rolled Content-Length
    framing with no external JSON library (stdlib only), avoiding an
    [ocaml-lsp]/[jsonrpc] bootstrap and a new opam dependency for this
    small method surface. Revisit if framing/typing pain appears. *)

type json =
  | Null
  | Bool of bool
  | Num of string (* raw JSON number, preserved verbatim *)
  | Str of string
  | Arr of json list
  | Obj of (string * json) list

let field name = function
  | Obj fields -> List.assoc_opt name fields
  | _ -> None

let as_string = function Str s -> Some s | _ -> None
let as_int = function Num raw -> int_of_string_opt raw | _ -> None

(** --- Encoding --- *)

let escape_into buf s =
  Buffer.add_char buf '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string buf "\\\""
      | '\\' -> Buffer.add_string buf "\\\\"
      | '\n' -> Buffer.add_string buf "\\n"
      | '\r' -> Buffer.add_string buf "\\r"
      | '\t' -> Buffer.add_string buf "\\t"
      | '\008' -> Buffer.add_string buf "\\b"
      | '\012' -> Buffer.add_string buf "\\f"
      | c when Char.code c < 0x20 ->
          Buffer.add_string buf (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char buf c)
    s;
  Buffer.add_char buf '"'

let to_string json =
  let buf = Buffer.create 256 in
  let rec encode = function
    | Null -> Buffer.add_string buf "null"
    | Bool true -> Buffer.add_string buf "true"
    | Bool false -> Buffer.add_string buf "false"
    | Num raw -> Buffer.add_string buf raw
    | Str s -> escape_into buf s
    | Arr items ->
        Buffer.add_char buf '[';
        List.iteri
          (fun i item ->
            if i > 0 then Buffer.add_char buf ',';
            encode item)
          items;
        Buffer.add_char buf ']'
    | Obj fields ->
        Buffer.add_char buf '{';
        List.iteri
          (fun i (k, v) ->
            if i > 0 then Buffer.add_char buf ',';
            escape_into buf k;
            Buffer.add_char buf ':';
            encode v)
          fields;
        Buffer.add_char buf '}'
  in
  encode json;
  Buffer.contents buf

(** --- Decoding --- *)

let parse_json s =
  let len = String.length s in
  let i = ref 0 in
  let fail msg = failwith (Printf.sprintf "invalid JSON at %d: %s" !i msg) in
  let skip_ws () =
    while !i < len && List.mem s.[!i] [ ' '; '\t'; '\n'; '\r' ] do
      incr i
    done
  in
  let add_utf8 buf cp =
    if cp < 0x80 then Buffer.add_char buf (Char.chr cp)
    else if cp < 0x800 then (
      Buffer.add_char buf (Char.chr (0xC0 lor (cp lsr 6)));
      Buffer.add_char buf (Char.chr (0x80 lor (cp land 0x3F))))
    else if cp < 0x10000 then (
      Buffer.add_char buf (Char.chr (0xE0 lor (cp lsr 12)));
      Buffer.add_char buf (Char.chr (0x80 lor ((cp lsr 6) land 0x3F)));
      Buffer.add_char buf (Char.chr (0x80 lor (cp land 0x3F))))
    else (
      Buffer.add_char buf (Char.chr (0xF0 lor (cp lsr 18)));
      Buffer.add_char buf (Char.chr (0x80 lor ((cp lsr 12) land 0x3F)));
      Buffer.add_char buf (Char.chr (0x80 lor ((cp lsr 6) land 0x3F)));
      Buffer.add_char buf (Char.chr (0x80 lor (cp land 0x3F))))
  in
  let hex4 () =
    if !i + 4 > len then fail "truncated \\u escape";
    let v = ref 0 in
    for _ = 1 to 4 do
      let c = s.[!i] in
      incr i;
      let d =
        match c with
        | '0' .. '9' -> Char.code c - Char.code '0'
        | 'a' .. 'f' -> Char.code c - Char.code 'a' + 10
        | 'A' .. 'F' -> Char.code c - Char.code 'A' + 10
        | _ -> fail "bad hex digit in \\u escape"
      in
      v := (!v lsl 4) lor d
    done;
    !v
  in
  let rec parse_string () =
    if !i >= len || s.[!i] <> '"' then fail "expected string";
    incr i;
    let buf = Buffer.create 64 in
    let rec loop () =
      if !i >= len then fail "unterminated string";
      let c = s.[!i] in
      incr i;
      match c with
      | '"' -> Buffer.contents buf
      | '\\' ->
          if !i >= len then fail "unterminated escape";
          let e = s.[!i] in
          incr i;
          (match e with
          | '"' -> Buffer.add_char buf '"'
          | '\\' -> Buffer.add_char buf '\\'
          | '/' -> Buffer.add_char buf '/'
          | 'n' -> Buffer.add_char buf '\n'
          | 'r' -> Buffer.add_char buf '\r'
          | 't' -> Buffer.add_char buf '\t'
          | 'b' -> Buffer.add_char buf '\008'
          | 'f' -> Buffer.add_char buf '\012'
          | 'u' ->
              let cp = hex4 () in
              if cp >= 0xD800 && cp <= 0xDBFF && !i + 1 < len && s.[!i] = '\\'
                 && s.[!i + 1] = 'u'
              then (
                i := !i + 2;
                let lo = hex4 () in
                if lo >= 0xDC00 && lo <= 0xDFFF then
                  add_utf8 buf
                    (0x10000 + ((cp - 0xD800) lsl 10) + (lo - 0xDC00))
                else fail "invalid surrogate pair")
              else add_utf8 buf cp
          | _ -> fail "unknown escape");
          loop ()
      | c ->
          Buffer.add_char buf c;
          loop ()
    in
    loop ()
  in
  let expect lit =
    let n = String.length lit in
    if !i + n > len || String.sub s !i n <> lit then fail "bad literal";
    i := !i + n
  in
  let rec parse_value () =
    skip_ws ();
    if !i >= len then fail "unexpected end";
    match s.[!i] with
    | '{' ->
        incr i;
        skip_ws ();
        let fields = ref [] in
        if !i < len && s.[!i] = '}' then (
          incr i;
          Obj [])
        else begin
          let rec loop () =
            skip_ws ();
            let k = parse_string () in
            skip_ws ();
            if !i >= len || s.[!i] <> ':' then fail "expected ':'";
            incr i;
            let v = parse_value () in
            fields := (k, v) :: !fields;
            skip_ws ();
            if !i >= len then fail "unterminated object";
            (match s.[!i] with
            | ',' ->
                incr i;
                loop ()
            | '}' -> incr i
            | _ -> fail "expected ',' or '}' in object")
          in
          loop ();
          Obj (List.rev !fields)
        end
    | '[' ->
        incr i;
        skip_ws ();
        if !i < len && s.[!i] = ']' then (
          incr i;
          Arr [])
        else begin
          let items = ref [] in
          let rec loop () =
            let v = parse_value () in
            items := v :: !items;
            skip_ws ();
            if !i >= len then fail "unterminated array";
            match s.[!i] with
            | ',' ->
                incr i;
                loop ()
            | ']' -> incr i
            | _ -> fail "expected ',' or ']' in array"
          in
          loop ();
          Arr (List.rev !items)
        end
    | '"' -> Str (parse_string ())
    | 't' ->
        expect "true";
        Bool true
    | 'f' ->
        expect "false";
        Bool false
    | 'n' ->
        expect "null";
        Null
    | '-' | '0' .. '9' ->
        let start = !i in
        while !i < len
          && List.mem s.[!i]
               [ '-'; '+'; '.'; 'e'; 'E'; '0'; '1'; '2'; '3'; '4'; '5'; '6';
                 '7'; '8'; '9' ]
        do
          incr i
        done;
        if !i = start then fail "bad number";
        Num (String.sub s start (!i - start))
    | _ -> fail "unexpected character"
  in
  skip_ws ();
  let v = parse_value () in
  skip_ws ();
  if !i <> len then fail "trailing characters";
  v

(** --- Content-Length framing over stdio --- *)

let write_message oc payload =
  Printf.fprintf oc "Content-Length: %d\r\n\r\n%s%!" (String.length payload)
    payload;
  Out_channel.flush oc

let read_message ic =
  let trim_trailing_cr line =
    let n = String.length line in
    if n > 0 && line.[n - 1] = '\r' then String.sub line 0 (n - 1) else line
  in
  let rec read_headers content_length =
    match In_channel.input_line ic with
    | None -> None
    | Some raw -> (
        let line = trim_trailing_cr raw in
        if line = "" then
          match content_length with
          | Some n -> Some n
          | None -> failwith "missing Content-Length header"
        else
          match String.split_on_char ':' line with
          | name :: value :: _ ->
              let name = String.lowercase_ascii (String.trim name) in
              if String.equal name "content-length" then
                (match int_of_string_opt (String.trim value) with
                | Some n -> read_headers (Some n)
                | None -> failwith "invalid Content-Length header")
              else read_headers content_length
          | _ -> read_headers content_length)
  in
  match read_headers None with
  | None -> None
  | Some n ->
      if n < 0 then failwith "negative Content-Length";
      In_channel.really_input_string ic n
