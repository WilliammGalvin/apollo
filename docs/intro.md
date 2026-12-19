---
id: intro
title: Apollo overview
slug: /intro
---

# Apollo overview

Apollo controls smart lights. You can control them three ways, and all
three go through the same small C core:

- a **Sun script**: declare your lights, then run one block of commands
- the **HTTP API**: five endpoints on a Go server at `:8080`
- the **dashboard**: a web page that talks to that API

A driver does the hardware-specific work at the bottom. Apollo ships two:
the Kasa driver, which sends commands to TP-Link bulbs, and a debug
driver, which only prints them. The debug driver is what the examples
here use, so you can try everything without a bulb on the network.

## Where to start

- Set Apollo up and run your first scene: [Quickstart](./quickstart.md)
- Learn Sun by reading an annotated scene: [Write Sun scenes](./sun-examples.md)
- Look up exact grammar and limits: [Sun language reference](./sun-language.md)

How the pieces fit together is on the [Architecture](./architecture.md)
page. The [APIs](./apis.md) page lists every HTTP endpoint and the
TypeScript client. Editor setup is on the [Editors and LSP](./editors.md)
page.

## Two limits to know about

- Kasa support covers the legacy port 9999 protocol only.
- This is release `1.0.0-beta.1`. The
  [changelog](https://github.com/WilliammGalvin/apollo/blob/main/CHANGELOG.md)
  lists what shipped in each release.
