---
id: groups-waits-loops
title: Groups, waits & loops
slug: /groups-waits-loops
description: Send one command to a group, build a routine from waits, and repeat a block with a loop.
---

# Groups, waits & loops

## Send one command to a whole group

[`groups.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/groups.sun)
uses the same declarations as the finite example and sends each
command to the group instead of to a single device:

```sun title="groups.sun (shortened)"
@group all = [A, B]
start:
  log "groups example"
  all on
  all hsv warm
  all brightness 60
  all off
```

`all on` reaches both devices. A group command runs on each member
in declaration order, so a group is how you address a room instead
of naming every bulb in it.

## Build a routine out of waits and loops

[`wake-up.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/wake-up.sun)
turns a light on warm, then raises the brightness step by step:

```sun title="wake-up.sun (shortened)"
start:
  log "wake up"
  A on
  A hsv warm
  A brightness 10
  wait 500ms
  A brightness 25
  wait 500ms
  A brightness 50
  % steps at 75 and 100 follow the same pattern
  log "awake"
```

Each step is its own statement, because Sun has no variables or
expressions: a routine reads from top to bottom, and the `wait`
between steps is what turns a list of commands into a ramp.

## Loop until you stop it

`loop inf:` repeats its block until you interrupt the program.
Run a scene like this yourself, by hand, and stop it with
Ctrl-C when you are done:

```sun
start:
  loop inf:
    A brightness 80
    wait 1s
    A brightness 40
    wait 1s
```

A fixed count such as `loop 3:` shows the same syntax with a known
end, which is the form to reach for in anything you run unattended.

Next: [Parallel scenes](./parallel-scenes.md).
