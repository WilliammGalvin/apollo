---
id: sun-examples
title: Write Sun scenes
slug: /sun-examples
---

# Write Sun scenes

A Sun scene has two parts. First you declare your devices, colors,
and groups. Then one `start:` block runs commands in order: turn a
device on, set its brightness, wait, loop. The examples use lights
— the flagship device class — but the same scenes work for any
device whose driver declares the capabilities you use: a
power-only plug takes `on` and `off`, and the checker rejects light
verbs on it before anything runs.

Here is a scene, shortened from
[`finite.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/finite.sun)
in the repository:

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

- `@device A using "debug"` declares device `A` inline, using the
  debug driver (no address needed: its endpoint kind is `none`).
  Devices registered once with `apollo devices add` are instead
  referenced by name alone, e.g. `@device kitchen_bulb`. The full
  example also declares `B` the same way.
- `@color warm = rgb 255 180 80` names a color. When you use the name
  in an `hsv` command, Sun converts it to HSV when the command runs.
- `@group all = [A, B]` declares a group. Groups hold devices, not
  other groups.
- `start:` opens the one block that runs. Declarations come before it,
  and there is exactly one `start:` per program. The old `main:`
  spelling is not accepted.
- Commands put the target first: `all on`, `A hsv warm`,
  `A brightness 80`. A target is a device or group name. A group
  command runs on each member device, in the order you declared them.
- `wait 500ms` pauses. Durations need a unit (`ms`, `s`, or `m`). A
  bare number after `wait` is an error.
- `loop 3:` runs its indented block three times. `loop 0:` never runs
  it. Indentation is what groups the block together.

Run it with `make run`. [Quickstart](./quickstart.md) explains the exit
codes.

## Send one command to a whole group

[`groups.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/groups.sun)
uses the same declarations and sends each command to the group instead
of to a single device:

```sun title="groups.sun (shortened)"
@group all = [A, B]
start:
  all on
  all hsv warm
  all brightness 60
```

`all on` reaches both devices. The full file also logs a message, sets
a color temperature, and turns everything off at the end.

## Build a routine out of waits and loops

[`wake-up.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/wake-up.sun)
turns a light on warm, then raises the brightness step by step, waiting
`500ms` between steps and logging `awake` at the end.

Each step is its own statement, because Sun v1 has no variables or
expressions. The order you write statements in is the order they run,
so a routine like this reads top to bottom.

## Run branches in parallel

[`parallel.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/parallel.sun)
runs part of a scene concurrently:

```sun title="parallel.sun"
@device A using "debug"
@device B using "debug"
start:
  parallel:
    A on
    loop 3:
      B brightness 50
      wait 100ms
  log "done"
  A off
```

Each statement in the `parallel:` block is a branch. Branches run at
the same time — one thread each, with `wait` pausing only its own
branch — and execution continues after the block when every branch
finishes. Commands to the same device are still serialized by the
scheduler, in submission order. A group command inside a branch
submits all its member jobs, then awaits them all. If a branch
fails, the block's queued jobs are cancelled and the whole program
stops with the error; interrupting the program (SIGINT) does the
same and exits `130`.

## Infinite loops run by hand only

`loop inf:` repeats its block until you interrupt the program. Run
scenes like this by hand only, and never in automated tests. A fixed count,
`loop 3:`, shows the same syntax without the risk. If you write an
infinite loop of your own, run it by hand and interrupt it when you are
done.

## What the checker rejects

Before any device is contacted, Sun checks your scene and rejects:

- duplicate device, group, or color names
- a device, group, or color you use but never declared
- a group that names a device you never declared
- values outside their ranges: RGB components 0–255, device port
  1–65535, loop count 0 or more (or `inf`). Command arguments are
  checked against the *driver's declared capability ranges* — for the
  bundled light drivers that is brightness 0–100, hue 0–360,
  saturation and value 0–100, color temperature 1800–10000 — and a
  verb the device's driver does not declare at all (say, `brightness`
  on the power-only simulated plug) is rejected too
- an endpoint that does not fit the driver's kind: an `address` is
  required for `tcp-host` drivers, an `id` for `id` drivers, and
  neither is allowed for `none` drivers

Exact grammar, token rules, and these ranges are in the
[Sun language reference](./sun-language.md).
