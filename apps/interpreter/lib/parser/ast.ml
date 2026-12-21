type range = {
  file : string;
  start_line : int;  (* 1-based *)
  start_col : int;  (* 0-based, for LSP *)
  end_line : int;
  end_col : int;
}
[@@deriving show]

let dummy_range =
  { file = ""; start_line = 1; start_col = 0; end_line = 1; end_col = 0 }

let col_of_position (p : Lexing.position) = p.pos_cnum - p.pos_bol

let range_of_positions (s : Lexing.position) (e : Lexing.position) : range =
  {
    file = s.pos_fname;
    start_line = s.pos_lnum;
    start_col = col_of_position s;
    end_line = e.pos_lnum;
    end_col = col_of_position e;
  }

(** [line_col_of_offset src off] converts a byte offset in [src] to a
    1-based line and 0-based column. Exported for the LSP (Task 10). *)
let line_col_of_offset src off =
  let off = min (max off 0) (String.length src) in
  let line = ref 1 and col = ref 0 in
  for i = 0 to off - 1 do
    if src.[i] = '\n' then (
      incr line;
      col := 0)
    else incr col
  done;
  (!line, !col)

let range_of_offsets ~file src start_off end_off : range =
  let start_line, start_col = line_col_of_offset src start_off in
  let end_line, end_col = line_col_of_offset src end_off in
  { file; start_line; start_col; end_line; end_col }

type endpoint =
  | Address of string (* [address "..."] — tcp-host drivers *)
  | Id of string (* [id "..."] — id drivers *)
[@@deriving show]

type device_ref =
  | Registered of string
      (* [@device NAME] — resolved against the registry (checker ctx) *)
  | Inline of {
      driver : string;
      endpoint : endpoint option;
      port : int option;
    }
[@@deriving show]

type device = {
  name : string;
  name_range : range;
  ref_ : device_ref;
  driver_range : range option;
  settle_ms : int option;
      (* inline form only; registered form takes settle from registry *)
  range : range;  (* whole declaration *)
}
[@@deriving show]

type colour = {
  name : string;
  name_range : range;
  r : int;
  r_range : range;
  g : int;
  g_range : range;
  b : int;
  b_range : range;
  range : range;  (* whole declaration *)
}
[@@deriving show]

type group = {
  name : string;
  name_range : range;
  members : (string * range) list;  (* device name with its use range *)
  range : range;  (* whole declaration *)
}
[@@deriving show]

type target = { name : string; range : range } [@@deriving show]

type hsv_arg =
  | HsvNumeric of {
      h : int * range;
      s : int * range;
      v : int * range;
    }
  | HsvNamed of target  (* reference to a declared colour *)
[@@deriving show]

type expr =
  | Log of string * range
  | Wait of int * range
  | DeviceOn of target
  | DeviceOff of target
  | DeviceBrightness of target * (int * range)
  | DeviceHsv of target * hsv_arg
  | DeviceTemp of target * (int * range)
  | Loop of (int * range) option * block * range
    (* [None] = [loop inf:]; range covers the loop header *)
  | Parallel of expr list * range
    (* each top-level expr is a branch; range covers the header *)
[@@deriving show]

and block = expr list [@@deriving show]

type program = {
  devices : device list;
  colours : colour list;
  groups : group list;
  main : block;
  range : range;  (* whole program / entry *)
}
[@@deriving show]
