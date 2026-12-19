(* Plain-assert test executable (repo test style: no alcove). Exits
   non-zero if any check fails.

   Q2 is pinned here (plan Task 4): hue in [0, 360) with 360 mapping to 0,
   saturation/value rounded to nearest integer (round half up on the
   non-negative quantities computed here). *)

let failures = ref 0

let check name cond =
  if cond then Printf.printf "ok - %s\n%!" name
  else (
    incr failures;
    Printf.printf "FAIL - %s\n%!" name)

let check_hsv name rgb expected =
  let got = Sun_color.rgb_to_hsv rgb in
  check
    (Printf.sprintf "%s: %s -> %s" name
       (match rgb with (r, g, b) -> Printf.sprintf "(%d,%d,%d)" r g b)
       (match got with
       | (h, s, v) -> Printf.sprintf "(%d,%d,%d)" h s v))
    (got = expected)

let () =
  check_hsv "rgb red to hsv" (255, 0, 0) (0, 100, 100);
  check_hsv "green" (0, 255, 0) (120, 100, 100);
  check_hsv "blue" (0, 0, 255) (240, 100, 100);
  check_hsv "white" (255, 255, 255) (0, 0, 100);
  check_hsv "black" (0, 0, 0) (0, 0, 0);
  (* 128/255 = 50.19...% -> 50 *)
  check_hsv "mid grey" (128, 128, 128) (0, 0, 50);
  (* spec example colour: h = 60*100/175 = 34.28 -> 34,
     s = 175/255*100 = 68.62 -> 69, v = 100 *)
  check_hsv "warm" (255, 180, 80) (34, 69, 100);
  (* hue just below red wraps through 360 and rounds to 360 -> 0 *)
  check_hsv "hue rounds 360 to 0" (255, 0, 1) (0, 100, 100);
  (* h = 360 - 60*10/255 = 357.64... -> 358 *)
  check_hsv "hue near 360" (255, 0, 10) (358, 100, 100);
  if !failures > 0 then (
    Printf.printf "%d check(s) failed\n%!" !failures;
    exit 1)
  else Printf.printf "all checks passed\n%!"
