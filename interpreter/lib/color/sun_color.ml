let round_nearest x =
  (* All quantities here are non-negative, so [x +. 0.5] truncated is
     round-half-up. Pinned by Q2 (see sun_color.mli). *)
  int_of_float (x +. 0.5)

let rgb_to_hsv (r, g, b) =
  let r = float_of_int r and g = float_of_int g and b = float_of_int b in
  let maxv = max r (max g b) and minv = min r (min g b) in
  let delta = maxv -. minv in
  let v = round_nearest (maxv /. 255. *. 100.) in
  let s = if maxv = 0. then 0 else round_nearest (delta /. maxv *. 100.) in
  let h_float =
    if delta = 0. then 0.
    else
      let h =
        if maxv = r then 60. *. ((g -. b) /. delta)
        else if maxv = g then 60. *. (((b -. r) /. delta) +. 2.)
        else 60. *. (((r -. g) /. delta) +. 4.)
      in
      let h = mod_float h 360. in
      if h < 0. then h +. 360. else h
  in
  let h = round_nearest h_float in
  let h = if h = 360 then 0 else h in
  (h, s, v)
