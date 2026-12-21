(** Parse [driver.sun] manifests by reusing the Sun lexer token stream.
    The scene grammar cannot be reused (declarative directives, no
    [start:] block), so tokens are grouped per [@directive ...] line
    group and interpreted here. *)

type threading = Serial | Per_device | Parallel

type manifest = {
  driver_name : string;
  plugin_file : string;
  abi : int;
  endpoint_kind : string;
  default_port : int option;
  threading : threading;
  capabilities : Sun_check.capability list;
}

let threading_to_string = function
  | Serial -> "serial"
  | Per_device -> "per-device"
  | Parallel -> "parallel"

type token = {
  kind : [ `At | `Word of string | `Int of int | `Str of string | `Dur of int ];
  line : int;
  col : int;
}

let tokenize_all src =
  let next_token = Sun_lexer.Lexer.tokenize ~fname:"driver.sun" src in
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

let valid_driver_name name =
  let ok_first c = c >= 'a' && c <= 'z' in
  let ok_rest c =
    (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c = '_' || c = '-'
  in
  let n = String.length name in
  n > 0 && ok_first name.[0] &&
  (let rec loop i = i >= n || (ok_rest name.[i] && loop (i + 1)) in loop 1)

let parse src =
  let errors = ref [] in
  let err tok msg =
    errors :=
      Printf.sprintf "%d:%d: %s" tok.line tok.col msg :: !errors
  in
  let dummy = { kind = `Word ""; line = 0; col = 0 } in
  let err0 msg = err dummy msg in
  let driver = ref None
  and plugin = ref None
  and abi = ref None
  and endpoint = ref None
  and default_port : (int option) ref = ref None
  and threading : threading option ref = ref None
  and capabilities : Sun_check.capability list ref = ref [] in
  let set_once slot tok name value =
    match !slot with
    | Some _ -> err tok (Printf.sprintf "duplicate @%s directive" name)
    | None -> slot := Some value
  in
  let word_of tok =
    match tok.kind with
    | `Word w -> Some w
    | _ -> None
  in
  let handle_capability dtok args =
    match args with
    | [] -> err dtok "@capability requires an id"
    | first :: rest ->
        (match word_of first with
        | None -> err first "@capability requires a capability id"
        | Some id ->
            let rec collect_ints toks acc =
              match toks with
              | { kind = `Int n; _ } :: tl -> collect_ints tl (n :: acc)
              | _ -> (List.rev acc, toks)
            in
            let ints, after = collect_ints rest [] in
            let settle =
              match after with
              | [ { kind = `Word w; _ }; { kind = `Dur n; _ } ]
                when String.equal (String.lowercase_ascii w) "settle" ->
                  n
              | [] -> 0
              | _ ->
                  (match after with
                  | t :: _ ->
                      err t
                        (Printf.sprintf
                           "unexpected token in @capability %s" id);
                      0
                  | [] -> 0)
            in
            let ranges =
              let rec pairs = function
                | [] -> Some []
                | [ _ ] -> None
                | a :: b :: tl ->
                    (match pairs tl with
                    | Some ps -> Some ((a, b) :: ps)
                    | None -> None)
              in
              pairs ints
            in
            (match ranges with
            | None ->
                err first
                  (Printf.sprintf
                     "@capability %s has an odd number of range bounds" id)
            | Some args_ranges ->
                List.iter
                  (fun (mn, mx) ->
                    if mn > mx then
                      err first
                        (Printf.sprintf
                           "@capability %s range %d-%d is empty" id mn mx))
                  args_ranges;
                capabilities :=
                  {
                    Sun_check.id;
                    args = args_ranges;
                    settle_ms = settle;
                  }
                  :: !capabilities))
  in
  let handle_directive dtok args =
    match word_of dtok with
    | None -> err dtok "expected a directive name after @"
    | Some raw ->
        let name = String.lowercase_ascii raw in
        (match name with
        | "driver" -> (
            match args with
            | [ t ] -> (
                match word_of t with
                | Some w ->
                    if valid_driver_name w then
                      set_once driver dtok name w
                    else
                      err t
                        (Printf.sprintf "invalid @driver name '%s'" w)
                | None -> err t "@driver requires a name")
            | _ -> err dtok "@driver requires exactly one name")
        | "plugin" -> (
            match args with
            | [ t ] -> (
                match t.kind with
                | `Str s ->
                    if
                      s = "" || s = "." || s = ".."
                      || String.contains s '/' || String.contains s '\\'
                    then
                      err t "@plugin must name a file inside the plugin folder"
                    else set_once plugin dtok name s
                | _ -> err t "@plugin requires a quoted file name")
            | _ -> err dtok "@plugin requires exactly one file name")
        | "abi" -> (
            match args with
            | [ { kind = `Int n; _ } as t ] ->
                if n <> 1 then
                  err t
                    (Printf.sprintf "unsupported @abi %d (want 1)" n)
                else set_once abi dtok name n
            | _ -> err dtok "@abi requires exactly one integer")
        | "endpoint" -> (
            match args with
            | [ t ] -> (
                match word_of t with
                | Some w ->
                    let kind = String.lowercase_ascii w in
                    if
                      String.equal kind "none"
                      || String.equal kind "tcp-host"
                      || String.equal kind "id"
                    then set_once endpoint dtok name kind
                    else
                      err t
                        (Printf.sprintf
                           "unknown @endpoint kind '%s' (want none, \
                            tcp-host or id)" w)
                | None -> err t "@endpoint requires a kind")
            | _ -> err dtok "@endpoint requires exactly one kind")
        | "default-port" -> (
            match args with
            | [ { kind = `Int n; _ } as t ] ->
                if n < 1 || n > 65535 then
                  err t
                    (Printf.sprintf "@default-port %d out of range 1-65535" n)
                else set_once default_port dtok name n
            | _ -> err dtok "@default-port requires exactly one integer")
        | "threading" -> (
            match args with
            | [ t ] -> (
                match word_of t with
                | Some w -> (
                    match String.lowercase_ascii w with
                    | "serial" -> set_once threading dtok name Serial
                    | "per-device" -> set_once threading dtok name Per_device
                    | "parallel" -> set_once threading dtok name Parallel
                    | _ ->
                        err t
                          (Printf.sprintf "unknown @threading '%s'" w))
                | None -> err t "@threading requires a value")
            | _ -> err dtok "@threading requires exactly one value")
        | "capability" -> handle_capability dtok args
        | _ -> err dtok (Printf.sprintf "unknown directive '@%s'" name))
  in
  let rec loop toks =
    match toks with
    | [] -> ()
    | { kind = `At; _ } :: [] -> err0 "dangling @ at end of manifest"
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
  (try loop (tokenize_all src)
   with Failure msg -> err0 msg);
  List.iter
    (fun (present, what) ->
      if not present then err0 (Printf.sprintf "missing %s directive" what))
    [
      (!driver <> None, "@driver");
      (!plugin <> None, "@plugin");
      (!abi <> None, "@abi");
      (!endpoint <> None, "@endpoint");
      (!threading <> None, "@threading");
    ];
  match !errors with
  | [] ->
      Ok
        {
          driver_name = Option.get !driver;
          plugin_file = Option.get !plugin;
          abi = Option.get !abi;
          endpoint_kind = Option.get !endpoint;
          default_port =
            (match !default_port with Some p -> Some p | None -> None);
          threading = Option.get !threading;
          capabilities = List.rev !capabilities;
        }
  | errs -> Error (List.rev errs)
