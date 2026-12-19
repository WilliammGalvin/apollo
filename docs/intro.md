---
id: intro
title: Apollo overview
slug: /intro
---

# Apollo overview

Want the power of the sun on your computer? Apollo is my overengineered
home lighting DSL and API. This repo currently contains three convenient ways to
control your lights:

- a **Sun script**: declare your lights, then run one block of commands
- the **HTTP API**: five endpoints on a Go server at `:8080`
- the **dashboard**: a web page that talks to that API

A driver does the hardware-specific work at the bottom, one per kind of
bulb and connection. Apollo ships the Kasa driver, which sends commands
to TP-Link bulbs over Wi-Fi. It also ships a debug driver, which only
prints commands instead of sending them. That is handy when you have no
bulb at hand: the examples here use it, so you can try everything first
and light up a real bulb after.

## Where to start

- Set Apollo up and run your first scene: [Quickstart](./quickstart.md)
- Learn Sun by reading an annotated scene: [Write Sun scenes](./sun-examples.md)
- Look up exact grammar and limits: [Sun language reference](./sun-language.md)

How the pieces fit together is on the [Architecture](./architecture.md)
page. How drivers and the C interface work, and how to build your own
API on them, is on [Drivers and the C interface](./drivers-and-c-interface.md).
The [APIs](./apis.md) page lists every HTTP endpoint and the TypeScript
client. Editor setup is on the [Editors and LSP](./editors.md) page.

## Two limits to know about

- Kasa support covers the legacy port 9999 protocol only.
- This is release `1.0.0-beta.1`. The
  [changelog](https://github.com/WilliammGalvin/apollo/blob/main/CHANGELOG.md)
  lists what shipped in each release.
