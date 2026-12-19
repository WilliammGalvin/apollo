(** [sun-lsp]: stdio JSON-RPC language server (diagnostics MVP).
    All logic lives in [Sun_lsp.Server]; this binary only wires stdio. *)

let () = exit (Sun_lsp.Server.run In_channel.stdin Out_channel.stdout)
