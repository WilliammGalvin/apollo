(** Device registry store over [Registry_parser]. *)

type entry = Registry_parser.entry = {
  name : string;
  driver : string;
  address : string option;
  device_id : string option;
  port : int option;
  settle_ms : int;
}

type registry = { entries : entry list; errors : (string * string) list }

let load path =
  if not (Sys.file_exists path) then { entries = []; errors = [] }
  else
    let src =
      try In_channel.with_open_text path In_channel.input_all
      with Sys_error _ -> ""
    in
    (match Registry_parser.parse_string src with
    | Ok entries -> { entries; errors = [] }
    | Error msgs ->
        {
          entries = [];
          errors = List.map (fun m -> (path, m)) msgs;
        })

let escape_string s =
  let b = Buffer.create (String.length s + 8) in
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\t' -> Buffer.add_string b "\\t"
      | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

let format_entries entries =
  let lines =
    List.map
      (fun (e : entry) ->
        let endpoint =
          match e.address with
          | Some a -> Printf.sprintf " address \"%s\"" (escape_string a)
          | None -> (
              match e.device_id with
              | Some i -> Printf.sprintf " id \"%s\"" (escape_string i)
              | None -> "")
        in
        let port =
          match e.port with Some p -> Printf.sprintf " port %d" p | None -> ""
        in
        let settle =
          if e.settle_ms <> 0 then
            Printf.sprintf " settle %dms" e.settle_ms
          else ""
        in
        Printf.sprintf "@device %s using \"%s\"%s%s%s\n" e.name
          (escape_string e.driver) endpoint port settle)
      entries
  in
  String.concat "" lines

let rec mkdir_p dir =
  if dir = "" || dir = "." then ()
  else begin
    let parent = Filename.dirname dir in
    if not (String.equal parent dir) then mkdir_p parent;
    (try Unix.mkdir dir 0o755 with Unix.Unix_error (Unix.EEXIST, _, _) -> ())
  end

let save_atomic path entries =
  let existing = load path in
  if existing.errors <> [] then
    Error
      (Printf.sprintf
         "%s has parse errors; refusing to overwrite it (fix it by hand \
          first): %s"
         path
         (String.concat "; "
            (List.map (fun (_p, m) -> m) existing.errors)))
  else
    let parent = Filename.dirname path in
    (try mkdir_p parent with Unix.Unix_error (_msg, _, _) ->
       (* fall through; open below will surface the real error *) ());
    let tmp = path ^ ".tmp." ^ string_of_int (Unix.getpid ()) in
    let result =
      try
        Out_channel.with_open_text tmp (fun oc ->
            Out_channel.output_string oc (format_entries entries));
        Unix.rename tmp path;
        Ok ()
      with
      | Sys_error msg -> Error msg
      | Unix.Unix_error (msg, _, _) -> Error (Unix.error_message msg)
    in
    (match result with
    | Ok () -> Ok ()
    | Error msg ->
        (try Sys.remove tmp with Sys_error _ -> ());
        Error msg)

let default_path () =
  let base =
    match Sys.getenv_opt "XDG_CONFIG_HOME" with
    | Some d when d <> "" -> d
    | _ -> (
        match Sys.getenv_opt "HOME" with
        | Some h -> Filename.concat h ".config"
        | None -> ".config")
  in
  Filename.concat base "apollo/devices.sun"

let to_device_infos (reg : registry) =
  List.map
    (fun (e : entry) ->
      let address =
        match e.address with Some a -> Some a | None -> e.device_id
      in
      {
        Sun_check.name = e.name;
        driver = e.driver;
        address;
        port = e.port;
        settle_ms = e.settle_ms;
      })
    reg.entries
