(** Parse [devices.sun] registry files by reusing the Sun lexer token
    stream, grouped per [@directive ...] like manifests. *)

type entry = {
  name : string;
  driver : string;
  address : string option;
  device_id : string option;
  port : int option;
  settle_ms : int;
}

type token = {
  kind : [ `At | `Word of string | `Int of int | `Str of string | `Dur of int ];
  line : int;
  col : int;
}

let tokenize_all src =
  let next_token = Sun_lexer.Lexer.tokenize ~fname:"devices.sun" src in
  let acc = ref [] in
  let stop = ref false in
  while not !stop do
    let tok, s, _e = next_token () in
    let line = s.Lexing.pos_lnum
    and col = s.Lexing.pos_cnum - s.Lexing.pos_bol in
    let add kind = acc := { kind; line; col } :: !acc in
    (match tok with
    | Sun_parser.Parser.AT -> add `At
    | Sun_parser.Parser.IDENT w -> add (`Word w)
    | Sun_parser.Parser.STRING s -> add (`Str s)
    | Sun_parser.Parser.INT n -> add (`Int n)
    | Sun_parser.Parser.DURATION n -> add (`Dur n)
    | Sun_parser.Parser.BRIGHTNESS -> add (`Word "brightness")
    | Sun_parser.Parser.HSV -> add (`Word "hsv")
    | Sun_parser.Parser.TEMP -> add (`Word "temp")
    | Sun_parser.Parser.ON -> add (`Word "on")
    | Sun_parser.Parser.OFF -> add (`Word "off")
    | Sun_parser.Parser.DEVICE -> add (`Word "device")
    | Sun_parser.Parser.COLOR -> add (`Word "color")
    | Sun_parser.Parser.GROUP -> add (`Word "group")
    | Sun_parser.Parser.START -> add (`Word "start")
    | Sun_parser.Parser.LOOP -> add (`Word "loop")
    | Sun_parser.Parser.INF -> add (`Word "inf")
    | Sun_parser.Parser.RGB -> add (`Word "rgb")
    | Sun_parser.Parser.LOG -> add (`Word "log")
    | Sun_parser.Parser.WAIT -> add (`Word "wait")
    | Sun_parser.Parser.USING -> add (`Word "using")
    | Sun_parser.Parser.ADDRESS -> add (`Word "address")
    | Sun_parser.Parser.ID -> add (`Word "id")
    | Sun_parser.Parser.PORT -> add (`Word "port")
    | Sun_parser.Parser.SETTLE -> add (`Word "settle")
    | Sun_parser.Parser.PARALLEL -> add (`Word "parallel")
    | Sun_parser.Parser.EOF -> stop := true
    | Sun_parser.Parser.NEWLINE | Sun_parser.Parser.INDENT
    | Sun_parser.Parser.DEDENT | Sun_parser.Parser.LBRACKET
    | Sun_parser.Parser.RBRACKET | Sun_parser.Parser.COMMA
    | Sun_parser.Parser.COLON | Sun_parser.Parser.EQ -> ());
  done;
  List.rev !acc

let parse_string src =
  let errors = ref [] in
  let err tok msg =
    errors :=
      Printf.sprintf "%d:%d: %s" tok.line tok.col msg :: !errors
  in
  let dummy = { kind = `Word ""; line = 0; col = 0 } in
  let err0 msg = err dummy msg in
  let entries : entry list ref = ref [] in
  let word_of tok =
    match tok.kind with
    | `Word w -> Some w
    | _ -> None
  in
  let lower_word tok =
    match word_of tok with
    | Some w -> String.lowercase_ascii w
    | None -> ""
  in
  let handle_device dtok args =
    (* @device NAME using STRING [address STRING | id STRING]
       [port INT] [settle DURATION] *)
    match args with
    | name_tok :: using_tok :: driver_tok :: rest -> (
        let name_ok = word_of name_tok in
        let using_ok =
          String.equal (lower_word using_tok) "using"
        in
        (match (name_ok, driver_tok.kind) with
        | Some name, `Str driver ->
            if not using_ok then
              err using_tok "expected 'using' after @device name"
            else if
              List.exists
                (fun (e : entry) -> String.equal e.name name)
                !entries
            then
              err name_tok
                (Printf.sprintf "duplicate @device '%s' in registry" name)
            else begin
              let address = ref None in
              let device_id = ref None in
              let port = ref None in
              let settle = ref 0 in
              let seen_opts : (string, unit) Hashtbl.t = Hashtbl.create 4 in
              let once kw tok =
                if Hashtbl.mem seen_opts kw then begin
                  err tok (Printf.sprintf "duplicate @device option '%s'" kw);
                  false
                end else begin
                  Hashtbl.add seen_opts kw ();
                  true
                end
              in
              let rec walk = function
                | [] -> ()
                | kw :: value :: tl -> (
                    let k = lower_word kw in
                    (match k with
                    | "address" -> (
                        match value.kind with
                        | `Str v ->
                            if !device_id <> None then
                              err value
                                "@device takes either address or id, not both"
                            else if once "address" kw then address := Some v
                        | _ -> err value "@device address requires a string")
                    | "id" -> (
                        match value.kind with
                        | `Str v ->
                            if !address <> None then
                              err value
                                "@device takes either address or id, not both"
                            else if once "id" kw then device_id := Some v
                        | _ -> err value "@device id requires a string")
                    | "port" -> (
                        match value.kind with
                        | `Int n ->
                            if n < 1 || n > 65535 then
                              err value
                                (Printf.sprintf
                                   "@device port %d out of range 1-65535" n)
                            else if once "port" kw then port := Some n
                        | _ -> err value "@device port requires an integer")
                    | "settle" -> (
                        match value.kind with
                        | `Dur n -> if once "settle" kw then settle := n
                        | _ ->
                            err value
                              "@device settle requires a duration (e.g. 800ms)")
                    | _ ->
                        err kw
                          (Printf.sprintf
                             "unknown @device option '%s'" (lower_word kw)));
                    walk tl)
                | [ lone ] ->
                    err lone
                      (Printf.sprintf
                         "dangling '%s' in @device %s"
                         (lower_word lone) name)
              in
              walk rest;
              entries :=
                {
                  name;
                  driver;
                  address = !address;
                  device_id = !device_id;
                  port = !port;
                  settle_ms = !settle;
                }
                :: !entries
            end
        | Some _, _ -> err driver_tok "@device using requires a driver string"
        | None, _ -> err name_tok "@device requires a name"))
    | _ -> err dtok "@device requires NAME using \"driver\" ..."
  in
  let handle_timing dtok args =
    match args with
    | name_tok :: settle_tok :: dur_tok :: [] -> (
        let name = word_of name_tok in
        let settle_ok = String.equal (lower_word settle_tok) "settle" in
        (match (name, dur_tok.kind) with
        | Some n, `Dur ms ->
            if not settle_ok then
              err settle_tok "expected 'settle' in @timing"
            else (
              match
                List.find_opt
                  (fun (e : entry) -> String.equal e.name n)
                  !entries
              with
              | None ->
                  err name_tok
                    (Printf.sprintf
                       "@timing refers to unknown device '%s'" n)
              | Some _ ->
                  entries :=
                    List.map
                      (fun (e : entry) ->
                        if String.equal e.name n then { e with settle_ms = ms }
                        else e)
                      !entries)
        | Some _, _ ->
            err dur_tok "@timing settle requires a duration (e.g. 800ms)"
        | None, _ -> err name_tok "@timing requires a device name"))
    | _ -> err dtok "@timing requires NAME settle DURATION"
  in
  let handle_directive dtok args =
    match word_of dtok with
    | None -> err dtok "expected a directive name after @"
    | Some raw -> (
        match String.lowercase_ascii raw with
        | "device" -> handle_device dtok args
        | "timing" -> handle_timing dtok args
        | other ->
            err dtok (Printf.sprintf "unknown directive '@%s'" other))
  in
  let rec loop toks =
    match toks with
    | [] -> ()
    | { kind = `At; _ } :: [] -> err0 "dangling @ at end of registry"
    | { kind = `At; _ } :: dtok :: tl ->
        let rec collect acc = function
          | [] -> (List.rev acc, [])
          | ({ kind = `At; _ } as h) :: tl2 -> (List.rev acc, h :: tl2)
          | h :: tl2 -> collect (h :: acc) tl2
        in
        let args, remaining = collect [] tl in
        handle_directive dtok args;
        loop remaining
    | t :: tl ->
        err t "expected a '@directive' at line start";
        loop tl
  in
  (try loop (tokenize_all src) with Failure msg -> err0 msg);
  match !errors with
  | [] -> Ok (List.rev !entries)
  | errs -> Error (List.rev errs)
