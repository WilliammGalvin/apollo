---
id: parallel-scenes
title: Parallel scenes
slug: /parallel-scenes
description: Run branches at the same time with parallel blocks, and watch them join in the debug output.
---

# Parallel scenes

Everything so far runs one command at a time. A `parallel:` block
is the one place a scene does several things at once:

[`parallel.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/parallel.sun)
turns `A` on in one branch while a loop pulses `B` in another:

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

Each statement in the block is a branch. Branches run at the same
time, and execution continues after the block only when every
branch has finished — `log "done"` waits for the loop, not just
for `A on`. A `wait` pauses only its own branch. Blocks nest: a
`parallel:` inside a branch forks again each time the branch
reaches it.

Run this scene on the debug driver and the timestamps make the
concurrency visible. Both branches print at `+0ms`. The looping
branch then steps every 100ms or so (`+101ms`, `+202ms`) while the
other branch is already done, and the block joins at about
`+304ms`, where the `log "done"` line and the final command land.

Commands to the same device never overlap, even from different
branches, and a failure in any branch stops the whole scene. The
full branch, ordering, and failure rules are in
[Concurrency](./sun-language.md#concurrency) in the Sun language
reference, and [Scheduler & concurrency](./scheduler-and-concurrency.md)
shows the scheduler ordering real runs of scenes like this one.
