---
id: add-your-own-device
title: Add your own device
slug: /add-your-own-device
description: Publish a driver as a plugin folder, verify it, register a device, and run a scene — no rebuild of Apollo.
---

# Add your own device

New hardware joins Apollo as a plugin folder containing two
things: a `driver.sun` manifest that declares what the device can
do, and a shared library built against Apollo's driver header
that does the work. Apollo discovers the folder, checks it, and
loads it — the core and the apps do not change.

## The folder

```text
my-driver/
├── driver.sun
└── libapollo_my_driver.so
```

A manifest for a power-only plug looks like this:

```sun title="driver.sun"
@driver my-driver
@plugin "libapollo_my_driver.so"
@abi 1
@endpoint none
@threading serial
@capability power 0 1 settle 0ms
```

Each `@capability` line declares a command, its argument ranges,
and its settle time. Those declarations are the contract
everywhere else in Apollo: the Sun checker enforces the ranges
before a scene runs, and the core enforces them again before the
driver sees a command. A light driver adds `brightness`,
`hsv`, and `color_temp` capabilities with their ranges the same
way — compare the bundled drivers' manifests in
`lib/drivers/` in the repository.

## Verify, register, run

Clone the folder into a plugins directory, then:

```bash title="Terminal"
apollo plugins verify   # manifest and library agree, library loads
apollo devices add porch --driver my-driver
apollo run porch.sun    # @device porch in your scene
```

`verify` checks a plugin without contacting hardware. Register
the device once with `devices add`, then name it in scenes like
any other device.

## Before you publish

Run your driver against the debug driver's habits: print what
would be sent, with timestamps, when something sounds wrong. The
debug driver exists so you can watch waits, settle gates, and
parallel branches play out — use it to confirm your driver's
commands arrive in the right order, with the right gaps, before
pointing them at real hardware.

The driver header and contract details live with the source: see
`lib/drivers/README.md` in the repository, and
[Drivers & devices](./drivers-and-devices.md) for the drivers
Apollo ships with.
