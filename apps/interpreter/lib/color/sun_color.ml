let round_half_up_div num den =
  (* [num/den] rounded half-up, for non-negative [num] and [den] > 0,
     in exact integer arithmetic (Q2). Floats mis-round exact .5
     cases (e.g. saturation 57.5 for rgb 17 17 40). *)
  (2 * num + den) / (2 * den)

let rgb_to_hsv (r, g, b) =
  let maxv = max r (max g b) and minv = min r (min g b) in
  let delta = maxv - minv in
  let v = round_half_up_div (maxv * 100) 255 in
  let s = if maxv = 0 then 0 else round_half_up_div (delta * 100) maxv in
  let h =
    if delta = 0 then 0
    else
      let num =
        if maxv = r then 60 * (g - b)
        else if maxv = g then (60 * (b - r)) + (120 * delta)
        else (60 * (r - g)) + (240 * delta)
      in
      let num = if num < 0 then num + (360 * delta) else num in
      let h = round_half_up_div num delta in
      if h = 360 then 0 else h
  in
  (h, s, v)
