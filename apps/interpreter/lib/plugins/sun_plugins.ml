(** Plugin discovery: scan plugin directories (highest precedence
    first) for [driver.sun] manifests. Partial context: invalid
    folders are reported, never fatal to the whole scan. *)

type threading = Manifest_parser.threading =
  | Serial
  | Per_device
  | Parallel

type capability = Sun_check.capability
type plugin_manifest = Manifest_parser.manifest

type plugin = {
  info : Sun_check.driver_info;
  folder : string;
  plugin_path : string;
  errors : string list;
  manifest : plugin_manifest option;
}

let threading_to_string = Manifest_parser.threading_to_string

let parse_manifest src = Manifest_parser.parse src

let read_file path =
  In_channel.with_open_text path In_channel.input_all

let is_directory path =
  try Sys.is_directory path with Sys_error _ -> false

let discover dirs =
  let valid_rev = ref [] in
  let errs_rev = ref [] in
  let seen : (string, string) Hashtbl.t = Hashtbl.create 16 in
  let add_err folder msg = errs_rev := (folder, msg) :: !errs_rev in
  let dirs =
    let seen_dirs : (string, unit) Hashtbl.t = Hashtbl.create 16 in
    List.filter
      (fun d ->
        if Hashtbl.mem seen_dirs d then false
        else (
          Hashtbl.add seen_dirs d ();
          true))
      dirs
  in
  List.iter
    (fun dir ->
      let entries =
        try Array.to_list (Sys.readdir dir) with Sys_error _ -> []
      in
      let entries = List.sort String.compare entries in
      List.iter
        (fun entry ->
          let folder = Filename.concat dir entry in
          if is_directory folder then
            let manifest_path = Filename.concat folder "driver.sun" in
            (match Hashtbl.find_opt seen entry with
            | Some prev ->
                add_err folder (Printf.sprintf "shadowed by %s" prev)
            | None ->
                Hashtbl.add seen entry folder;
                if not (Sys.file_exists manifest_path) then
                  add_err folder "missing driver.sun"
                else
                  let src =
                    try read_file manifest_path
                    with Sys_error msg -> add_err folder msg; ""
                  in
                  match parse_manifest src with
                | Error msgs ->
                    List.iter (add_err folder) msgs
                | Ok m ->
                    if not (String.equal m.driver_name entry) then
                      add_err folder
                        (Printf.sprintf
                           "@driver '%s' does not match folder name '%s'"
                           m.driver_name entry)
                    else
                      let info : Sun_check.driver_info =
                        {
                          name = m.driver_name;
                          endpoint_kind = m.endpoint_kind;
                          default_port = m.default_port;
                          capabilities = m.capabilities;
                        }
                      in
                      valid_rev :=
                        {
                          info;
                          folder;
                          plugin_path = Filename.concat folder m.plugin_file;
                          errors = [];
                          manifest = Some m;
                        }
                        :: !valid_rev))
        entries)
    dirs;
  (List.rev !valid_rev, List.rev !errs_rev)

let to_context plugins =
  {
    Sun_check.drivers = List.map (fun (p : plugin) -> p.info) plugins;
    devices = [];
  }

let upward_lib_drivers () =
  let rec search depth dir =
    if depth < 0 then None
    else
      let candidate = Filename.concat dir "lib/drivers" in
      if Sys.file_exists (Filename.concat candidate "kasa/driver.sun") then
        Some candidate
      else
        let parent = Filename.dirname dir in
        if String.equal parent dir then None else search (depth - 1) parent
  in
  search 8 (Sys.getcwd ())

let plugin_dirs () =
  let from_env =
    match Sys.getenv_opt "APOLLO_PLUGIN_PATH" with
    | None -> []
    | Some v ->
        String.split_on_char ':' v |> List.filter (fun s -> s <> "")
  in
  let xdg =
    let nonempty = function Some ("" as _v) -> None | v -> v in
    match nonempty (Sys.getenv_opt "XDG_DATA_HOME") with
    | Some home -> [ Filename.concat home "apollo/plugins" ]
    | None -> (
        match nonempty (Sys.getenv_opt "HOME") with
        | Some home ->
            [ Filename.concat home ".local/share/apollo/plugins" ]
        | None -> [])
  in
  let exe_dir =
    let exe = Sys.executable_name in
    let dir = Filename.dirname exe in
    if Filename.is_relative dir then Filename.concat (Sys.getcwd ()) dir
    else dir
  in
  let share =
    match Sys.getenv_opt "APOLLO_PREFIX" with
    | Some prefix when prefix <> "" ->
        Filename.concat prefix "share/apollo/plugins"
    | _ -> Filename.concat exe_dir "../share/apollo/plugins"
  in
  let dev = match upward_lib_drivers () with Some d -> [ d ] | None -> [] in
  from_env @ xdg @ [ "plugins"; share ] @ dev

let default_plugin_dirs = plugin_dirs

let build_context ~drivers ~devices =
  {
    Sun_check.drivers = List.map (fun (p : plugin) -> p.info) drivers;
    devices;
  }

let load_context_with_plugins () =
  let plugins, disc_errs = discover (plugin_dirs ()) in
  let registry = Sun_devices.load (Sun_devices.default_path ()) in
  let ctx =
    build_context ~drivers:plugins
      ~devices:(Sun_devices.to_device_infos registry)
  in
  (ctx, plugins, disc_errs @ registry.errors)

let load_context () =
  let ctx, _plugins, errs = load_context_with_plugins () in
  (ctx, errs)

let json_escape s =
  let b = Buffer.create (String.length s + 8) in
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when c < ' ' ->
          Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

let manifest_to_json (m : plugin_manifest) =
  let caps =
    m.capabilities
    |> List.map (fun (c : Sun_check.capability) ->
           let args =
             c.args
             |> List.map (fun (mn, mx) ->
                    Printf.sprintf "[%d,%d]" mn mx)
             |> String.concat ","
           in
           Printf.sprintf "{\"id\":\"%s\",\"args\":[%s],\"settle_ms\":%d}"
             (json_escape c.id) args c.settle_ms)
    |> String.concat ","
  in
  let port =
    match m.default_port with None -> 0 | Some p -> p
  in
  Printf.sprintf
    "{\"name\":\"%s\",\"endpoint_kind\":\"%s\",\"default_port\":%d,\"threading\":\"%s\",\"capabilities\":[%s]}"
    (json_escape m.driver_name) (json_escape m.endpoint_kind) port
    (threading_to_string m.threading) caps

let upward_find rel =
  let rec search depth dir =
    if depth < 0 then None
    else
      let candidate = Filename.concat dir rel in
      if Sys.file_exists candidate then Some candidate
      else
        let parent = Filename.dirname dir in
        if String.equal parent dir then None else search (depth - 1) parent
  in
  search 8 (Sys.getcwd ())

let load_registry_for plugins =
  let registry = Apollo.registry_new () in
  List.iter
    (fun (p : plugin) ->
      match Apollo.load_plugin registry p.plugin_path with
      | Ok () -> ()
      | Error _ ->
          (match upward_find ("build/lib/drivers/" ^ p.info.name) with
           | Some dir -> ignore (Apollo.load_directory registry dir)
           | None -> ()))
    plugins;
  registry

let driver_matches_manifest (p : plugin) (d : Apollo.driver_descriptor) =
  match p.manifest with
  | None -> false
  | Some m ->
      let manifest_caps =
        List.map
          (fun (c : Sun_check.capability) -> (c.id, c.args, c.settle_ms))
          m.capabilities
      in
      let port_ok =
        match (m.default_port, d.d_default_port) with
        | None, None -> true
        | Some a, Some b -> a = b
        | _ -> false
      in
      String.equal d.d_name m.driver_name
      && String.equal d.d_endpoint_kind m.endpoint_kind
      && port_ok
      && String.equal d.d_threading (threading_to_string m.threading)
      && d.d_capabilities = manifest_caps

(** Runtime re-validation: compare each loaded descriptor against its
    manifest; mismatched plugins are dropped from the context. *)
let filter_runtime_mismatches ctx plugins =
  let registry = load_registry_for plugins in
  let bad : string list ref = ref [] in
  List.iter
    (fun (p : plugin) ->
      match Apollo.driver_info registry p.info.name with
      | None ->
          bad := p.info.name :: !bad;
          Printf.eprintf
            "warning: plugin '%s': descriptor not loadable at runtime \
             (missing or invalid .so at %s); driver excluded\n%!"
            p.info.name p.plugin_path
      | Some d ->
          if not (driver_matches_manifest p d) then (
            bad := p.info.name :: !bad;
            Printf.eprintf
              "warning: plugin '%s': descriptor disagrees with manifest \
               %s; driver excluded\n%!"
              p.info.name p.folder))
    plugins;
  Apollo.registry_free registry;
  {
    ctx with
    Sun_check.drivers =
      List.filter
        (fun (di : Sun_check.driver_info) -> not (List.mem di.name !bad))
        ctx.Sun_check.drivers;
  }
