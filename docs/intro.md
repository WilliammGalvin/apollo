---
id: intro
title: Apollo overview
slug: /intro
---

# Apollo overview

Want the power of the sun on your computer? Apollo is my overengineered
home lighting DSL and API. This repo currently contains one way to
control your lights:

- a **Sun script**: declare your lights, then run one block of commands

A driver does the hardware-specific work at the bottom, one per kind of
bulb and connection. Drivers are plugins: Apollo ships Kasa (TP-Link
bulbs over Wi-Fi), a debug driver that only prints commands, and a
power-only simulated plug, and it loads third-party plugin folders
the same way. Devices are configured once with
`apollo devices add` and then named in scenes; a scene can also
declare an inline one-off device. That is handy when you have no
bulb at hand: the examples here use the debug driver, so you can try
everything first and light up a real bulb after.

## Where to start

- Set Apollo up and run your first scene: [Quickstart](./quickstart.md)
- Learn Sun by reading an annotated scene: [Write Sun scenes](./sun-examples.md)
- Look up exact grammar and limits: [Sun language reference](./sun-language.md)

How the pieces fit together is on the [Architecture](./architecture.md)
page. How drivers and the C interface work, and how to build your own
API on them, is on [Drivers and the C interface](./drivers-and-c-interface.md).
The [APIs](./apis.md) page describes the OCaml API. Editor setup is
on the [Editors and LSP](./editors.md) page.

## Two limits to know about

- Kasa support covers the legacy port 9999 protocol only.
- This is release `1.0.0-beta.1`. The
  [changelog](https://github.com/WilliammGalvin/apollo/blob/main/CHANGELOG.md)
  lists what shipped in each release.
