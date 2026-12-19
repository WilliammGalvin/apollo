open Sun_parser
open Ast

type range = Ast.range

type diagnostic = {
  range : range;
  message : string;
  severity : [ `Error ];
}
[@@deriving show]

val known_drivers : string list
(** Static driver list (Q9 default), in one place. *)

val check_program : Ast.program -> diagnostic list
(** All semantic errors in [prog], accumulated (never raises). One checker
    serves the interpreter (fatal, non-zero exit) and the LSP
    (publishDiagnostics, source = "sun"). Temperature range is not checked
    (Q1 is an open decision). *)
