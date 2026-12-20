(** [apollo] CLI: [run <file.sun>], [plugins list], [plugins verify].

    Verification proves validity, not safety: a plugin is arbitrary
    native code running with your privileges, probe included. *)

let usage () =
  Printf.eprintf
    "Usage:\n  apollo run <file.sun>\n  apollo plugins list [--json]\n  \
     apollo plugins verify [--json] [name]\n%!";
  exit 2

let json_escape s =
  let b = Buffer.create (String.length s + 8) in
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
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
        ctx.drivers;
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
  try Sun_eval.Eval.eval_program program with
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
  | Some path -> Some path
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

let run_probe helper so_path json_path =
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
      let ready, _, _ = Unix.select [ r_fd ] [] [] 5.0 in
      if ready = [] then (
        Unix.kill pid Sys.sigkill;
        ignore (Unix.waitpid [] pid);
        Unix.close r_fd;
        (false, [ "probe timed out" ]))
      else
        let ic = Unix.in_channel_of_descr r_fd in
        let line =
          try In_channel.input_line ic with End_of_file -> ""
        in
        In_channel.close ic;
        ignore (Unix.waitpid [] pid);
        let valid = contains_sub line "\"valid\":true" in
        (valid, extract_errors line)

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
      | Some _rel ->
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
              let _valid, perrs = run_probe helper p.plugin_path json_path in
              (try Sys.remove json_path with Sys_error _ -> ());
              perrs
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
    let items =
      List.map
        (fun (nm, es) ->
          Printf.sprintf "{\"name\":\"%s\",\"valid\":%s,\"errors\":[%s]}"
            (json_escape nm)
            (if es = [] then "true" else "false")
            (String.concat ","
               (List.map (fun e -> "\"" ^ json_escape e ^ "\"") es)))
        results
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
  | _ -> usage ()
