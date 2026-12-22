---
id: scheduler-and-concurrency
title: Scheduler & concurrency
slug: /scheduler-and-concurrency
description: How parallel branches share devices through the job scheduler — per-device order, round-robin fairness, and settle gates you can watch in the debug output.
---

# Scheduler & concurrency

Every device command in a scene — sequential or parallel — runs as
a job in Apollo's C scheduler. Sun decides what runs when; the
scheduler decides what actually reaches each device, and in what
order. Three rules are visible in the output of any scene you run
on the debug driver.

## One device, one job at a time

Two commands for the same device never overlap, even when they
come from different `parallel:` branches. Within a device they
run in the order they were submitted.

## Ready devices take turns

Devices are served round-robin: when several devices have work
ready, the scheduler rotates through them instead of draining
one device's queue first. A device that is waiting on its settle
gate (below) never blocks devices that are ready — its pause is
its own.

## Settling is a gap after a command

Each capability declares a settle time: the minimum gap *after*
its command completes before that device's next job runs. It is
spacing between commands to one device, imposed without holding
up work on other devices.

## Watch it happen

[`in-depth-parallel.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/in-depth-parallel.sun)
ends with two branches driving one device, `stage`, which declares
`settle 200ms`, alongside an uncontended device. The debug output
(exact milliseconds vary slightly between runs):

```text title="in-depth-parallel.sun, phase 3 (excerpt)"
[DEBUG +1215ms] :0 -> brightness 30    ← stage, branch 1
[DEBUG +1215ms] :0 -> brightness 55    ← lamp_right, not blocked
[DEBUG +1415ms] :0 -> brightness 70    ← stage, branch 2 (+200ms)
[DEBUG +1615ms] :0 -> brightness 30    ← stage, branch 1 (+200ms)
[DEBUG +1815ms] :0 -> brightness 70    ← stage, branch 2 (+200ms)
[DEBUG +2015ms] :0 -> brightness 30
[DEBUG +2215ms] :0 -> brightness 70
```

Read it as the scheduler working: the two branches take turns on
`stage` in submission order, exactly 200ms of settle between its
jobs, while `lamp_right` runs at the same moment as the first
`stage` job instead of waiting behind the gate.

The exact rules — submission order, how settle combines across
capabilities, what a group command submits inside a branch, and
what cancellation does on error or interrupt — are stated in
[Concurrency](./sun-language.md#concurrency) in the Sun language
reference. This page shows what those rules look like when a
scene runs.
