---
id: intro
title: Apollo overview
slug: /intro
---

# Apollo overview

Want the power of the sun on your computer? Apollo is a driver
platform for Sun-controlled devices. A device class is a set of
capabilities a driver declares — power, brightness, color
temperature — and anything that declares them is first-class. Lights
are the flagship class and the worked example in these docs, not the
boundary of the system.

There is one way to control devices:

- a **Sun script**: declare your devices, then run one block of
  commands

A driver does the hardware-specific work at the bottom, translating
capability commands into a device's own protocol. Drivers are
plugins: Apollo ships Kasa (TP-Link bulbs over Wi-Fi), a debug
driver that only prints commands, and a power-only simulated plug,
and it loads third-party plugin folders the same way. Clone a
driver into a plugins directory, run `apollo plugins verify`,
register your device once with `apollo devices add`, and name it in
scenes — no need to recompile Apollo. A scene can also declare an
inline one-off device. That is handy when you have no device at
hand: the examples here use the debug driver, so you can try
everything first and send real commands after.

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
