(* Plain-assert test executable (repo test style: no alcove). Exits
   non-zero if any check fails. Requires libapollo.so on
   LD_LIBRARY_PATH (the Apollo library dlopens it), e.g.
   LD_LIBRARY_PATH=build dune test from the repo root, after the
   CMake build. Uses only the debug driver; no physical bulb. *)

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok - %s\n%!" name
  else (
    incr failures;
    Printf.printf "FAIL - %s\n%!" name)

let () =
  check "unknown connector is an error"
    (match Apollo.create_connector "nope" with
     | Error _ -> true
     | Ok _ -> false);
  check "debug light init + on succeeds"
    (match Apollo.create_connector "debug" with
     | Ok c -> (
         match Apollo.init ~host:"x" ~port:9999 c with
         | Ok l -> Result.is_ok (Apollo.on l)
         | Error _ -> false)
     | Error _ -> false);
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
