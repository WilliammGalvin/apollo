---
id: architecture
title: Architecture
slug: /architecture
description: How a command travels from a Sun scene through the C core to a driver.
---

# Architecture

Apollo is layered so that a new kind of device needs one new driver
plugin and nothing else:

**drivers → C core → apps**

Apps talk to the C core. Drivers do the hardware-specific work at
the bottom, and know nothing about Sun. The core in the middle
finds the right driver, checks the command against what that
driver declares, and routes it.

| Layer | What it does |
|---|---|
| Drivers | Each driver is a plugin folder. It declares its capabilities — ranges, settle times, threading — in a manifest, exports one entry point, and turns each command into its device's own protocol. |
| C core | Loads plugins, validates every invocation against the declared capability ranges, and runs each command as a scheduled job. |
| Apps | The `apollo` CLI and `sun-lsp` share one Sun frontend — lexer, parser, and checker — so an error in your editor is the error a run would report. |

## Follow one command

Say a Sun line reads `A brightness 50`:

1. **The app hands the command to the core.** The interpreter does
   not format hardware commands. That is the driver's job.
2. **The core routes it as a job.** The command enters the
   scheduler, which serves ready devices in rotation and never
   runs two jobs for the same device at once. Before the driver
   sees it, the core validates the invocation against the driver's
   declared ranges. See
   [Scheduler & concurrency](./scheduler-and-concurrency.md).
3. **The driver sends it.** Kasa serializes the command and sends
   it to the bulb. Debug prints it instead. If building or sending
   fails, the core returns an error and nothing is sent.
4. **The error travels back.** The interpreter reports the failure
   and stops.

To support new hardware, publish a plugin folder, run
`apollo plugins verify` on it, and register devices with
`apollo devices add` — the core and the apps stay as they are. See
[Add your own device](./add-your-own-device.md).

## Try it with no hardware

You never need a bulb to test Apollo. The debug driver prints
commands with timestamps instead of sending them, the simulated
plug touches no hardware at all, and the checker rejects an
unknown device or color, or a value outside its range, before
anything reaches a device.
