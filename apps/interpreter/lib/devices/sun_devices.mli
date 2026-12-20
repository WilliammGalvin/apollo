(** Device registry: [devices.sun] parsing, atomic save, and mapping
    to checker [Sun_check.device_info] entries. *)

type entry = Registry_parser.entry = {
  name : string;
  driver : string;
  address : string option;
  device_id : string option;
  port : int option;
  settle_ms : int;
}

type registry = { entries : entry list; errors : (string * string) list }

val load : string -> registry
(** Missing file yields an empty registry with no errors. *)

val save_atomic : string -> entry list -> (unit, string) result
(** Write [entries] to [path] via temp file + rename. Refuses (Error,
    file unchanged) when the existing file has parse errors. *)

val default_path : unit -> string
(** [\`$XDG_CONFIG_HOME/apollo/devices.sun\` or
    [\`~/.config/apollo/devices.sun\`]. *)

val to_device_infos : registry -> Sun_check.device_info list

val format_entries : entry list -> string
(** Registry file text for [entries] (used by [save_atomic]). *)
