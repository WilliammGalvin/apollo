(* Task 1 spike, OCaml half (scheduler plan): do N OCaml threads block
   on separate C futures without serializing on the domain lock?
   Each thread sleeps 200ms (releases the runtime lock, like a blocking
   foreign call) then performs a blocking ctypes call ([Apollo.on])
   against the debug driver. If threads serialize, the batch takes
   ~800ms; in parallel it takes ~200-400ms.
   LOCALLY UNRUN (no OCaml toolchain on the spike machine -- see
   lib/core/test/spike_notes.md); executed by CI. *)

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok - %s\n%!" name
  else (
    incr failures;
    Printf.printf "FAIL - %s\n%!" name)

let rec upward_find depth rel dir =
  if depth < 0 then None
  else
    let candidate = Filename.concat dir rel in
    if Sys.file_exists candidate then Some candidate
    else
      let parent = Filename.dirname dir in
      if String.equal parent dir then None
      else upward_find (depth - 1) rel parent

let () =
  (match upward_find 8 "build/lib/drivers/debug/libapollo_debug.so" (Sys.getcwd ()) with
  | None -> check "debug plugin .so found in build tree" false
  | Some path ->
      let registry = Apollo.registry_new () in
      check "load debug plugin" (Result.is_ok (Apollo.load_plugin registry path));
      (match
         Apollo.open_device registry ~driver:"debug" ~address:(Some "127.0.0.1")
           ~port:(Some 9999) ~settle_ms:0
       with
      | Error msg ->
          Printf.printf "open debug failed: %s\n%!" msg;
          check "debug open" false
      | Ok dev ->
          let t0 = Unix.gettimeofday () in
          let results = Array.make 4 false in
          let threads =
            List.init 4 (fun i ->
                Thread.create
                  (fun () ->
                    (* blocking section, mirroring a blocked foreign
                       await: sleep releases the runtime lock *)
                    ignore (Unix.select [] [] [] 0.2);
                    results.(i) <- Result.is_ok (Apollo.on dev))
                  ())
          in
          List.iter Thread.join threads;
          let dt = Unix.gettimeofday () -. t0 in
          Printf.printf "spike: 4 threads x 200ms batch: %.3fs\n%!" dt;
          check "all spike threads completed" (Array.for_all Fun.id results);
          check "spike batch parallel (<0.6s, serialized would be ~0.8s)" (dt < 0.6));
      Apollo.registry_free registry);
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
