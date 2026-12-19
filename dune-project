(lang dune 3.21)

(using menhir 2.1)

(name interpreter)

(generate_opam_files true)

(source
 (github williammgalvin/apollo))

(authors "William Galvin <liam.galvin@bell.net>")

(maintainers "William Galvin <liam.galvin@bell.net>")

(license MIT)

(documentation https://github.com/williammgalvin/apollo#readme)

(package
 (name interpreter)
 (version 1.0.0-beta.1)
 (synopsis "Apollo smart-light control with the Sun scene-runner interpreter")
 (description "Apollo is a smart-light control project built around a C lighting core, pluggable connectors/drivers, a Go HTTP API, an OCaml interpreter for the Sun lighting script language, and a dashboard. The Sun interpreter reads a Sun script and executes light commands against the native library.")
 (depends ocaml dune menhir sedlex ctypes ctypes-foreign (ppx_deriving (= show)))
 (tags
  ("smart-lighting" "sun" "interpreter" "apollo")))

; See the complete stanza docs at https://dune.readthedocs.io/en/stable/reference/dune-project/index.html
