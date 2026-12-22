---
id: sun-examples
title: Write Sun scenes
slug: /sun-examples
description: Declare devices, colors, and groups, then run one start block of commands.
---

# Write Sun scenes

A Sun scene has two parts. You declare your devices, colors, and
groups first. Then a single `start:` block runs commands in order:
turn a device on, set its brightness, wait, loop.

The examples use lights, but the same form works for any device whose
driver declares the capabilities you use. A power-only plug takes
`on` and `off`; a light verb on it is an error before anything runs.

[`finite.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/finite.sun)
runs this scene (declarations for `B` follow the same pattern as `A`):

```sun title="finite.sun (shortened)"
@device A using "debug"
@color warm = rgb 255 180 80
@group all = [A, B]
start:
  log "finite example"
  all on
  A hsv warm
  wait 500ms
  loop 3:
    A brightness 80
    wait 0s
  all off
```

What each line does:

- `@device A using "debug"` declares device `A` inline with the
  debug driver, which needs no address. A device you registered once
  with `apollo devices add` is named on its own, for example
  `@device kitchen`.
- `@color warm = rgb 255 180 80` names a color. When you pass the
  name to `hsv`, Sun converts it at run time.
- `@group all = [A, B]` declares a group. Groups hold devices, not
  other groups.
- `start:` opens the one block that runs. Declarations come before
  it, and a program has exactly one `start:` block.
- Commands put the target first: `all on`, `A hsv warm`,
  `A brightness 80`. A target is a device or group name. A group
  command runs on each member device in declaration order.
- `wait 500ms` pauses. Durations need a unit — `ms`, `s`, or `m`. A
  bare number after `wait` is an error.
- `loop 3:` runs its indented block three times. `loop 0:` never
  runs it. Indentation groups the block.

Run it with `make run` from the [Quickstart](./quickstart.md), which
also explains the exit codes.

## Errors Sun catches before anything runs

Sun checks your scene before any device is contacted, and rejects:

- duplicate device, group, or color names
- a device, group, or color you use but never declared
- a group that names a device you never declared
- values outside their ranges: RGB components 0–255, device port
  1–65535, loop count 0 or more (or `inf`). Command arguments are
  checked against the *driver's declared capability ranges* — for the
  bundled light drivers, brightness 0–100, hue 0–360, saturation and
  value 0–100, color temperature 1800–10000. A verb the device's
  driver does not declare is rejected too: `brightness` on the
  power-only simulated plug, for example.
- an endpoint that does not fit the driver's kind: an `address` is
  required for `tcp-host` drivers, an `id` for `id` drivers, and
  neither is allowed for `none` drivers

Exact grammar, token rules, and ranges are in the
[Sun language reference](./sun-language.md).

Next: [Groups, waits & loops](./groups-waits-loops.md).
