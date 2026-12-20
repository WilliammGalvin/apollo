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

val default_plugin_dirs : unit -> string list

val manifest_to_json : plugin_manifest -> string

val upward_find : string -> string option
(** Search [Sys.getcwd ()] upward (max 8 levels) for a relative path;
    development-tree fallback used by the CLI/eval loaders. *)
