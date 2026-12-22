---
id: intro
title: Apollo overview
slug: /intro
description: What Apollo is, how drivers fit in, and where to start.
---

# Apollo overview

Apollo controls devices through Sun scripts. You declare the
devices you want to use, then write one block of commands. A driver
turns each command into that device's own protocol.

A driver declares what its devices can do. For a light, those
capabilities are power, brightness, and color temperature. A plug
might declare only power. Any device whose driver declares a
capability can be used the same way, so the examples here use
lights, but nothing about Apollo stops at lights.

Apollo ships three drivers: Kasa, for TP-Link bulbs over Wi-Fi; a
debug driver, which prints a timestamped copy of each command
instead of sending it; and a simulated plug, which accepts only
power commands and never talks to hardware. You can run every
example on this site with no device attached.

## Where to start

- Set Apollo up and run your first scene: [Quickstart](./quickstart.md)
- Put a real bulb, or a driver of your own, to work:
  [Drivers & devices](./drivers-and-devices.md)
- Learn Sun by reading annotated scenes:
  [Write Sun scenes](./sun-examples.md)
- Look up exact grammar and limits:
  [Sun language reference](./sun-language.md)
