(** RGB to HSV conversion for named Sun colours.

    Q2 pinned rounding (plan Task 4): hue is in [0, 360) — a hue that
    rounds to 360 maps to 0; saturation and value are percentages in
    [0, 100], rounded to the nearest integer (round half up). Grey
    colours (delta = 0) have hue 0 and saturation 0. *)
val rgb_to_hsv : int * int * int -> int * int * int
