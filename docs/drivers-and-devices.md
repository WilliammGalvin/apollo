---
id: drivers-and-devices
title: Drivers & devices
slug: /drivers-and-devices
description: The drivers Apollo ships with, and how to register devices and manage plugins.
---

# Drivers & devices

A driver is a plugin folder: a `driver.sun` manifest plus a shared
library. Apollo discovers the folders on its plugin path, checks
them, and loads them by name — no rebuild of Apollo required. A
scene names a driver in each `@device` declaration, directly or
through a registered device.

## The drivers Apollo ships with

| Driver | Registered name | Endpoint | What it does |
|---|---|---|---|
| Kasa | `"kasa"` | `tcp-host` (default port 9999) | Sends commands to TP-Link bulbs over Wi-Fi |
| Debug | `"debug"` | `none` | Prints each command with an elapsed timestamp instead of sending it |
| Simulated plug | `"simulated_plug"` | `none` | Power-only driver for testing; never talks to hardware |

The debug driver is the one to learn on: the examples on this site
run on it — or on the simulated plug where a power-only device is
needed — with no bulb attached, and its timestamps show waits,
settle gaps, and parallel branches as they happen.

## Register a device once

`apollo devices` manages the devices in
`~/.config/apollo/devices.sun`. Register a bulb once, then name it
in scenes:

```bash title="Terminal"
apollo devices add kitchen --driver kasa --host 192.168.1.20
apollo devices list
apollo devices show kitchen
apollo devices discover --driver kasa
```

In a scene, a registered device is named on its own:
`@device kitchen`. A one-off device can instead be declared inline
with its driver, as the examples do with
`@device spare using "debug"`.

## Check a plugin before you run it

```bash title="Terminal"
apollo plugins list     # discovered drivers
apollo plugins verify   # check every plugin without contacting hardware
```

`verify` confirms that a plugin's manifest and library agree, that
the library loads, and that every declared capability builds. Run
it after adding a driver folder, before trusting it in a scene.

If a real bulb does not respond, check the driver name in your
`@device` declaration, then run the scene on the debug driver to
see what would have been sent.

To publish a driver of your own, see
[Add your own device](./add-your-own-device.md).
