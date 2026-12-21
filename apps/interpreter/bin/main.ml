(** [apollo] CLI: [run <file.sun>], [plugins list], [plugins verify].

    Verification proves validity, not safety: a plugin is arbitrary
    native code running with your privileges, probe included. *)

let usage () =
  Printf.eprintf
    "Usage:\n  apollo run <file.sun>\n  apollo plugins list [--json]\n  \
     apollo plugins verify [--json] [name]\n  \
     apollo devices add NAME --driver D (--host H|--id I) [--port N] \
     [--settle DURATION]\n  \
     apollo devices list [--json]\n  \
     apollo devices show NAME\n  \
     apollo devices discover [--driver D] [--json]\n%!";
  exit 2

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

let discover_all () =
  Sun_plugins.discover (Sun_plugins.default_plugin_dirs ())

let load_registry_for plugins =
  let registry = Apollo.registry_new () in
  List.iter
    (fun (p : Sun_plugins.plugin) ->
      match Apollo.load_plugin registry p.plugin_path with
      | Ok () -> ()
      | Error _ ->
          (match
             Sun_plugins.upward_find ("build/lib/drivers/" ^ p.info.name)
           with
          | Some dir -> ignore (Apollo.load_directory registry dir)
          | None -> ()))
    plugins;
  registry

let driver_matches_manifest (p : Sun_plugins.plugin)
    (d : Apollo.driver_descriptor) =
  let m = Option.get p.manifest in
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
  && String.equal d.d_threading (Sun_plugins.threading_to_string m.threading)
  && d.d_capabilities = manifest_caps

(** Runtime re-validation (spec section 9): compare each loaded
    descriptor against its manifest; mismatched plugins are dropped
    from the context (previous [verify] results are never trusted).
    A scene referencing a dropped driver then fails in the checker,
    which runs before any device is contacted. *)
let filter_runtime_mismatches ctx plugins =
  let registry = load_registry_for plugins in
  let bad : string list ref = ref [] in
  List.iter
    (fun (p : Sun_plugins.plugin) ->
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

let run_scene file =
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
        Printf.eprintf "%s: %s\n%!" file msg;
        exit 1
  in
  let ctx0, plugins, errs = Sun_plugins.load_context_with_plugins () in
  List.iter
    (fun (folder, msg) ->
      Printf.eprintf "warning: %s: %s\n%!" folder msg)
    errs;
  (* runtime enforcement: descriptor must agree with manifest *)
  let ctx = filter_runtime_mismatches ctx0 plugins in
  (match Sun_check.check_program ctx program with
  | [] -> ()
  | diags ->
      List.iter
        (fun (d : Sun_check.diagnostic) ->
          Printf.eprintf "%s:%d:%d: %s\n%!" d.range.file d.range.start_line
            d.range.start_col d.message)
        diags;
      exit 1);
  (* SIGINT lifecycle: cancel queued jobs, await running ones (in
     [eval_program] cleanup), exit 130. *)
  Sys.set_signal Sys.sigint
    (Sys.Signal_handle (fun _ -> Sun_eval.Eval.interrupt ()));
  try Sun_eval.Eval.eval_program ctx program with
  | Sun_eval.Eval.Interrupted -> exit 130
  | Failure msg ->
      Printf.eprintf "%s\n%!" msg;
      exit 1

let plugins_list json =
  let plugins, errs = discover_all () in
  if json then (
    let valid =
      List.map
        (fun (p : Sun_plugins.plugin) ->
          Printf.sprintf
            "{\"name\":\"%s\",\"folder\":\"%s\",\"valid\":true,\"errors\":[]}"
            (json_escape p.info.name) (json_escape p.folder))
        plugins
    in
    let invalid =
      List.map
        (fun (folder, msg) ->
          Printf.sprintf
            "{\"name\":\"\",\"folder\":\"%s\",\"valid\":false,\"errors\":[\"%s\"]}"
            (json_escape folder) (json_escape msg))
        errs
    in
    Printf.printf "[%s]\n%!" (String.concat "," (valid @ invalid)))
  else (
    List.iter
      (fun (p : Sun_plugins.plugin) ->
        let caps =
          String.concat ","
            (List.map (fun (c : Sun_check.capability) -> c.id) p.info.capabilities)
        in
        Printf.printf "%s\t%s\tcaps: %s\n%!" p.info.name p.folder caps)
      plugins;
    List.iter
      (fun (folder, msg) ->
        Printf.printf "invalid\t%s\t%s\n%!" folder msg)
      errs)

let find_upward rel =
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

let locate_probe () =
  match Sys.getenv_opt "APOLLO_PLUGIN_PROBE" with
  | Some path -> if Sys.file_exists path then Some path else None
  | None ->
      let exe_dir = Filename.dirname Sys.executable_name in
      let candidates =
        [
          Filename.concat exe_dir "../libexec/apollo/apollo-plugin-probe";
          "build/tools/apollo-plugin-probe";
        ]
      in
      (match List.find_opt Sys.file_exists candidates with
      | Some p -> Some p
      | None -> find_upward "build/tools/apollo-plugin-probe")

let rec run_probe helper so_path json_path =
  let r_fd, w_fd = Unix.pipe () in
  match Unix.fork () with
  | 0 ->
      Unix.dup2 w_fd Unix.stdout;
      Unix.close r_fd;
      Unix.close w_fd;
      (try
         if String.contains helper '/' then
           Unix.execv helper [| helper; so_path; json_path |]
         else Unix.execvp helper [| helper; so_path; json_path |]
       with _ -> exit 127)
  | pid ->
      Unix.close w_fd;
      (* Read one JSON line under a total 5s deadline: a probe that
         writes a partial line and then hangs must not hang [verify].
         The exit status is part of the verdict: a missing, crashing,
         or malformed probe is invalid, never a pass. *)
      let buf = Buffer.create 256 in
      let chunk = Bytes.create 4096 in
      let deadline = Unix.gettimeofday () +. 5.0 in
      let timed_out = ref false in
      let got_newline = ref false in
      let rec loop () =
        if not !got_newline then begin
          let remaining = deadline -. Unix.gettimeofday () in
          if remaining <= 0. then timed_out := true
          else begin
            let ready, _, _ = Unix.select [ r_fd ] [] [] remaining in
            if ready = [] then timed_out := true
            else begin
              let n = Unix.read r_fd chunk 0 (Bytes.length chunk) in
              if n = 0 then ()
              else begin
                Buffer.add_subbytes buf chunk 0 n;
                if
                  (let s = Buffer.contents buf in
                   (try String.index s '\n' >= 0 with Not_found -> false))
                then got_newline := true;
                loop ()
              end
            end
          end
        end
      in
      loop ();
      if !timed_out then Unix.kill pid Sys.sigkill;
      let _wpid, status = Unix.waitpid [] pid in
      Unix.close r_fd;
      let line = Buffer.contents buf in
      let exited_ok = status = Unix.WEXITED 0 in
      let valid = exited_ok && contains_sub line "\"valid\":true" in
      if valid then (true, extract_errors line)
      else if !timed_out then (false, [ "probe timed out" ])
      else
        let errs = extract_errors line in
        ( false,
          if errs <> [] then errs
          else [ "probe failed or reported invalid (no valid verdict)" ] )

and contains_sub s sub =
  let n = String.length sub and h = String.length s in
  let rec loop i =
    if i + n > h then false
    else if String.sub s i n = sub then true
    else loop (i + 1)
  in
  if n = 0 then true else loop 0

and extract_errors line =
  match
    (try Some (String.index line '[') with Not_found -> None)
  with
  | None -> []
  | Some start -> (
      let rest =
        if start + 1 >= String.length line then ""
        else String.sub line (start + 1) (String.length line - start - 1)
      in
      match String.index_opt rest ']' with
      | None -> []
      | Some rel ->
          let rest = String.sub rest 0 rel in
          let inside =
            String.split_on_char ',' rest
            |> List.map String.trim
            |> List.filter (fun s -> s <> "" && s <> "]")
            |> List.map (fun s ->
                   let s =
                     if String.length s >= 2 && s.[0] = '"'
                     then String.sub s 1 (String.length s - 1)
                     else s
                   in
                   if String.length s > 0 && s.[String.length s - 1] = '"'
                   then String.sub s 0 (String.length s - 1)
                   else s)
          in
          List.filter (fun s -> s <> "") inside)

let plugins_verify json name_filter =
  let plugins, errs = discover_all () in
  let selected =
    match name_filter with
    | None -> plugins
    | Some wanted ->
        List.filter
          (fun (p : Sun_plugins.plugin) -> String.equal p.info.name wanted)
          plugins
  in
  let name_missing =
    match name_filter with
    | None -> false
    | Some wanted ->
        not
          (List.exists
             (fun (p : Sun_plugins.plugin) -> String.equal p.info.name wanted)
             plugins)
  in
  let probe = locate_probe () in
  let results =
    List.map
      (fun (p : Sun_plugins.plugin) ->
        let static_errors =
          if p.errors = [] then [] else p.errors
        in
        let probe_errors =
          match (probe, p.manifest) with
          | None, _ -> [ "apollo-plugin-probe helper not found" ]
          | Some _, None -> [ "plugin has no manifest" ]
          | Some helper, Some m ->
              let json_path =
                Filename.temp_file "apollo-manifest" ".json"
              in
              let oc = Out_channel.open_text json_path in
              Out_channel.output_string oc (Sun_plugins.manifest_to_json m);
              Out_channel.close oc;
              let valid, perrs = run_probe helper p.plugin_path json_path in
              (try Sys.remove json_path with Sys_error _ -> ());
              if valid && perrs = [] then []
              else if perrs = [] then [ "probe reported invalid" ]
              else perrs
        in
        (p.info.name, static_errors @ probe_errors))
      selected
  in
  let scan_errors =
    match name_filter with
    | Some _ -> []
    | None -> errs
  in
  let all_valid =
    (not name_missing)
    && List.for_all (fun (_n, es) -> es = []) results
    && scan_errors = []
  in
  if json then begin
    let missing_items =
      match name_filter with
      | Some wanted when name_missing ->
          [
            Printf.sprintf
              "{\"name\":\"%s\",\"valid\":false,\"errors\":[\"not found\"]}"
              (json_escape wanted);
          ]
      | _ -> []
    in
    let items =
      List.map
        (fun (nm, es) ->
          Printf.sprintf "{\"name\":\"%s\",\"valid\":%s,\"errors\":[%s]}"
            (json_escape nm)
            (if es = [] then "true" else "false")
            (String.concat ","
               (List.map (fun e -> "\"" ^ json_escape e ^ "\"") es)))
        results
      @ missing_items
      @ List.map
          (fun (folder, msg) ->
            Printf.sprintf
              "{\"name\":\"\",\"folder\":\"%s\",\"valid\":false,\"errors\":[\"%s\"]}"
              (json_escape folder) (json_escape msg))
          scan_errors
    in
    Printf.printf "[%s]\n%!" (String.concat "," items)
  end else begin
    List.iter
      (fun (nm, es) ->
        if es = [] then Printf.printf "%s: ok\n%!" nm
        else
          Printf.printf "%s: INVALID\n%!" nm;
        List.iter (fun e -> Printf.printf "  %s\n%!" e) es)
      results;
    List.iter
      (fun (folder, msg) -> Printf.printf "invalid %s: %s\n%!" folder msg)
      scan_errors;
    (match name_filter with
    | Some wanted when name_missing ->
        Printf.printf "%s: not found\n%!" wanted
    | _ -> ())
  end;
  if not all_valid then exit 1

(* --- devices subcommands --- *)

let parse_duration_ms s =
  let n = String.length s in
  let digits_ok str =
    str <> ""
    && (let rec loop i = i >= String.length str || (str.[i] >= '0' && str.[i] <= '9' && loop (i + 1)) in
        loop 0)
  in
  let num_prefix len =
    let p = String.sub s 0 len in
    if digits_ok p then int_of_string_opt p else None
  in
  if n > 2 && String.sub s (n - 2) 2 = "ms" then num_prefix (n - 2)
  else if n > 1 && s.[n - 1] = 's' then
    match num_prefix (n - 1) with
    | Some v when v <= max_int / 1000 -> Some (v * 1000)
    | _ -> None
  else if n > 1 && s.[n - 1] = 'm' then
    match num_prefix (n - 1) with
    | Some v when v <= max_int / 60000 -> Some (v * 60000)
    | _ -> None
  else None

let flag_value args flag =
  let rec loop = function
    | [] -> None
    | a :: b :: tl when String.equal a flag -> Some b
    | _ :: tl -> loop tl
  in
  loop args

let has_flag args flag = List.exists (String.equal flag) args

(** Validate subcommand flags strictly: known value flags take exactly
    one non-flag value, unknown/duplicated/missing-value flags are
    rejected ([None] -> caller prints usage, exit 2). *)
let validate_flags value_flags bool_flags args =
  let starts_with_dashes s =
    String.length s >= 2 && s.[0] = '-' && s.[1] = '-'
  in
  let rec loop vals bools = function
    | [] -> Some (vals, bools)
    | a :: tl when List.mem a bool_flags -> loop vals (a :: bools) tl
    | a :: b :: tl when List.mem a value_flags && not (starts_with_dashes b) ->
        if List.mem_assoc a vals then None else loop ((a, b) :: vals) bools tl
    | _ -> None
  in
  loop [] [] args

let flag_or_none flag vals = List.assoc_opt flag vals

let valid_device_name name =
  let n = String.length name in
  let ok_char c =
    (c >= 'a' && c <= 'z')
    || (c >= 'A' && c <= 'Z')
    || (c >= '0' && c <= '9')
    || c = '_' || c = '.' || c = '-'
  in
  n > 0 && name.[0] <> '-' && (let rec loop i = i >= n || (ok_char name.[i] && loop (i + 1)) in loop 0)

let devices_fail msg =
  Printf.eprintf "apollo devices: %s\n%!" msg;
  exit 1

let load_registry_checked () =
  let path = Sun_devices.default_path () in
  let reg = Sun_devices.load path in
  (match reg.errors with
  | [] -> ()
  | errs ->
      List.iter
        (fun (_p, m) -> Printf.eprintf "warning: %s: %s\n%!" path m)
        errs);
  (path, reg)

let entry_address (e : Sun_devices.entry) =
  match e.address with Some a -> Some a | None -> e.device_id

let devices_add name rest =
  if not (valid_device_name name) then begin
    Printf.eprintf
      "apollo devices: invalid device name '%s' (use letters, digits, \
       '_', '.' or '-', not starting with '-')\n%!" name;
    exit 2
  end;
  let vals =
    match
      validate_flags [ "--driver"; "--host"; "--id"; "--port"; "--settle" ] [] rest
    with
    | Some (vals, _bools) -> vals
    | None -> usage ()
  in
  let driver_s = flag_or_none "--driver" vals in
  let host = flag_or_none "--host" vals in
  let idv = flag_or_none "--id" vals in
  let port_s = flag_or_none "--port" vals in
  let settle_s = flag_or_none "--settle" vals in
  let driver_name =
    match driver_s with
    | Some d -> d
    | None -> devices_fail "add requires --driver D"
  in
  let port =
    match port_s with
    | None -> None
    | Some v -> (
        match int_of_string_opt v with
        | Some p when p >= 1 && p <= 65535 -> Some p
        | _ -> devices_fail (Printf.sprintf "invalid --port '%s'" v))
  in
  let settle_ms =
    match settle_s with
    | None -> 0
    | Some v -> (
        match parse_duration_ms v with
        | Some ms -> ms
        | None -> devices_fail (Printf.sprintf "invalid --settle '%s'" v))
  in
  (* validate driver exists, matches its manifest at runtime, and
     endpoint kind matches *)
  let ctx, plugins, _errs = Sun_plugins.load_context_with_plugins () in
  let info =
    List.find_opt
      (fun (di : Sun_check.driver_info) -> String.equal di.name driver_name)
      ctx.drivers
  in
  let info =
    match info with
    | Some i -> i
    | None ->
        devices_fail
          (Printf.sprintf "unknown driver '%s' (no discovered plugin)" driver_name)
  in
  let plugin =
    List.find_opt
      (fun (p : Sun_plugins.plugin) -> String.equal p.info.name driver_name)
      plugins
  in
  (match plugin with
  | None ->
      devices_fail
        (Printf.sprintf "unknown driver '%s' (no discovered plugin)" driver_name)
  | Some p -> (
      let registry = load_registry_for [ p ] in
      let matches =
        match Apollo.driver_info registry p.info.name with
        | Some d -> driver_matches_manifest p d
        | None -> false
      in
      Apollo.registry_free registry;
      if not matches then
        devices_fail
          (Printf.sprintf
             "driver '%s' failed runtime descriptor validation" driver_name)));
  let address, device_id =
    match (host, idv, info.endpoint_kind) with
    | Some h, None, "tcp-host" -> (Some h, None)
    | None, Some i, "id" -> (None, Some i)
    | None, None, "none" -> (None, None)
    | Some _, Some _, _ ->
        devices_fail "add takes --host or --id, not both"
    | Some _, _, kind ->
        devices_fail
          (Printf.sprintf "--host is only for tcp-host drivers (driver '%s' is '%s')"
             driver_name kind)
    | None, Some _, kind ->
        devices_fail
          (Printf.sprintf "--id is only for id drivers (driver '%s' is '%s')"
             driver_name kind)
    | None, None, kind ->
        devices_fail
          (Printf.sprintf
             "driver '%s' (endpoint kind '%s') requires an endpoint: \
              use --host H or --id I"
             driver_name kind)
  in
  let path, reg = load_registry_checked () in
  if List.exists (fun (e : Sun_devices.entry) -> String.equal e.name name) reg.entries then
    devices_fail (Printf.sprintf "device '%s' already exists in %s" name path);
  let entry =
    {
      Registry_parser.name;
      driver = driver_name;
      address;
      device_id;
      port;
      settle_ms;
    }
  in
  (match Sun_devices.save_atomic path (reg.entries @ [ entry ]) with
  | Ok () ->
      Printf.printf "added %s (driver %s)\n%!" name driver_name
  | Error msg -> devices_fail msg)

let devices_list json =
  let _path, reg = load_registry_checked () in
  if json then begin
    let items =
      List.map
        (fun (e : Sun_devices.entry) ->
          let addr =
            match entry_address e with
            | Some a -> "\"" ^ json_escape a ^ "\""
            | None -> "null"
          in
          let port =
            match e.port with None -> "null" | Some p -> string_of_int p
          in
          Printf.sprintf
            "{\"name\":\"%s\",\"driver\":\"%s\",\"address\":%s,\"port\":%s,\"settle_ms\":%d}"
            (json_escape e.name) (json_escape e.driver) addr port e.settle_ms)
        reg.entries
    in
    Printf.printf "[%s]\n%!" (String.concat "," items)
  end else
    List.iter
      (fun (e : Sun_devices.entry) ->
        let addr = Option.value ~default:"" (entry_address e) in
        let port =
          match e.port with
          | Some p -> string_of_int p
          | None -> "default"
        in
        Printf.printf "%s\t%s\t%s\t%s\tsettle %dms\n%!" e.name e.driver addr
          port e.settle_ms)
      reg.entries

let devices_show name =
  let _path, reg = load_registry_checked () in
  match
    List.find_opt (fun (e : Sun_devices.entry) -> String.equal e.name name) reg.entries
  with
  | None -> devices_fail (Printf.sprintf "unknown device '%s'" name)
  | Some e ->
      Printf.printf "name: %s\n%!" e.name;
      Printf.printf "driver: %s\n%!" e.driver;
      (match entry_address e with
      | Some a -> Printf.printf "address: %s\n%!" a
      | None -> ());
      (match e.port with
      | Some p -> Printf.printf "port: %d\n%!" p
      | None -> ());
      Printf.printf "settle_ms: %d\n%!" e.settle_ms

let devices_discover driver_filter json =
  let plugins, _errs = Sun_plugins.discover (Sun_plugins.plugin_dirs ()) in
  let selected =
    match driver_filter with
    | None -> plugins
    | Some wanted ->
        List.filter
          (fun (p : Sun_plugins.plugin) -> String.equal p.info.name wanted)
          plugins
  in
  (match driver_filter with
  | Some wanted
    when not
           (List.exists
              (fun (p : Sun_plugins.plugin) -> String.equal p.info.name wanted)
              plugins) ->
      devices_fail (Printf.sprintf "unknown driver '%s'" wanted)
  | _ -> ());
  let registry = load_registry_for selected in
  let items = ref [] in
  let unsupported = ref [] in
  List.iter
    (fun (p : Sun_plugins.plugin) ->
      match Apollo.discover registry p.info.name with
      | Ok candidates ->
          List.iter
            (fun (c : Apollo.discovered) ->
              if json then
                items :=
                  Printf.sprintf
                    "{\"driver\":\"%s\",\"name\":\"%s\",\"address\":\"%s\",\"port\":%d}"
                    (json_escape p.info.name) (json_escape c.dsc_name)
                    (json_escape c.dsc_address) c.dsc_port
                  :: !items
              else
                Printf.printf "%s %s %d\n%!" c.dsc_name c.dsc_address c.dsc_port)
            candidates
      | Error msg ->
          let is_unsupported = contains_sub msg "APOLLO_ERR_UNSUPPORTED" in
          unsupported := p.info.name :: !unsupported;
          if json then
            items :=
              Printf.sprintf "{\"driver\":\"%s\",\"error\":\"%s\"}"
                (json_escape p.info.name)
                (json_escape
                   (if is_unsupported then "discovery not supported"
                    else "discovery failed: " ^ msg))
              :: !items
          else if is_unsupported then
            Printf.printf "%s: discovery not supported\n%!" p.info.name
          else Printf.printf "%s: discovery failed: %s\n%!" p.info.name msg)
    selected;
  Apollo.registry_free registry;
  ignore unsupported;
  if json then
    Printf.printf "[%s]\n%!" (String.concat "," (List.rev !items))

let () =
  let args = Array.to_list Sys.argv in
  match args with
  | _prog :: "run" :: [ file ] -> run_scene file
  | _prog :: "plugins" :: "list" :: rest ->
      let json = List.exists (String.equal "--json") rest in
      let others =
        List.filter (fun a -> not (String.equal "--json" a)) rest
      in
      if others <> [] then usage () else plugins_list json
  | _prog :: "plugins" :: "verify" :: rest ->
      let json = List.exists (String.equal "--json" ) rest in
      let positional =
        List.filter (fun a -> not (String.equal "--json" a)) rest
      in
      (match positional with
      | [] -> plugins_verify json None
      | [ name ] -> plugins_verify json (Some name)
      | _ -> usage ())
  | _prog :: "devices" :: "add" :: name :: rest -> devices_add name rest
  | _prog :: "devices" :: "list" :: rest ->
      let json = has_flag rest "--json" in
      let others =
        List.filter (fun a -> not (String.equal "--json" a)) rest
      in
      if others <> [] then usage () else devices_list json
  | _prog :: "devices" :: "show" :: [ name ] -> devices_show name
  | _prog :: "devices" :: "discover" :: rest ->
      (match validate_flags [ "--driver" ] [ "--json" ] rest with
      | None -> usage ()
      | Some (vals, bools) ->
          devices_discover (flag_or_none "--driver" vals)
            (List.mem "--json" bools))
  | _ -> usage ()
