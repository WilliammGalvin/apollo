(** Plugin manifest parsing and discovery ([driver.sun] folders). *)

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

val threading_to_string : threading -> string

val parse_manifest : string -> (plugin_manifest, string list) result

val discover : string list -> plugin list * (string * string) list

val to_context : plugin list -> Sun_check.context

val plugin_dirs : unit -> string list
(** Plugin search dirs in precedence order:
    [APOLLO_PLUGIN_PATH] split on ':', then
    [\$XDG_DATA_HOME/apollo/plugins] (fallback
    [~/.local/share/apollo/plugins]), then [./plugins], then bundled
    [<prefix>/share/apollo/plugins] ([APOLLO_PREFIX] override or
    exe-relative). Empty entries dropped. Development-tree
    [lib/drivers] appended last when found upward. *)

val default_plugin_dirs : unit -> string list

val build_context :
  drivers:plugin list -> devices:Sun_check.device_info list -> Sun_check.context

val load_context :
  unit -> Sun_check.context * (string * string) list
(** Shared CLI/LSP context: plugin discovery + device registry.
    Returns the context plus collected discovery/registry errors
    (partial context: invalid folders/devices are excluded, never
    fatal wholesale). *)

val load_context_with_plugins :
  unit -> Sun_check.context * plugin list * (string * string) list

val manifest_to_json : plugin_manifest -> string

val load_registry_for : plugin list -> Apollo.registry
(** Load every plugin's [.so] into a fresh registry (with the
    development build-tree fallback). Caller frees the registry. *)

val driver_matches_manifest : plugin -> Apollo.driver_descriptor -> bool

val filter_runtime_mismatches :
  Sun_check.context -> plugin list -> Sun_check.context
(** Drop drivers whose loaded descriptor disagrees with their
    manifest (or fails to load), warning on stderr. Shared by the
    CLI [run] path and the LSP so both reject the same drivers. *)

val upward_find : string -> string option
(** Search [Sys.getcwd ()] upward (max 8 levels) for a relative path;
    development-tree fallback used by the CLI/eval loaders. *)
