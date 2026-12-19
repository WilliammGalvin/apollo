---
id: sun-examples
title: Sun in practice
slug: /sun-examples
---

# Sun in practice

Sun is Apollo's small scene-runner language: you declare your devices, colours, and groups up top, then write one `start:` block of plain commands — turn this on, set that brightness, wait a moment — and the interpreter carries it out in order. This page teaches it by walking the repo's own finite, debug-driver examples; the [Sun spec](/spec/sun-language) governs every normative detail, and where this page teaches loosely, the spec will correct it precisely.

## The finite example, annotated

The full file is [`apps/interpreter/examples/finite.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/finite.sun) in the repository — finite, debug-driver, near-zero waits, safe for automated checks. Here's a short excerpt with the meaning filled in:

```sun
@device A [ "127.0.0.1", 9999, "debug" ]
@color warm = rgb 255 180 80
@group all = [A, B]
start:
  log "finite example"
  all on
  A hsv warm
  wait 500ms
  loop 3:
    A brightness 80
    wait 0s
  all off
```

What's going on, line by line:

- `@device A [ "127.0.0.1", 9999, "debug" ]` declares a device named `A`: host, port, and driver name. (The full example also declares `B`, writing the group line against both.)
- `@color warm = rgb 255 180 80` names a colour. A named colour used in `hsv` converts RGB→HSV at command time.
- `@group all = [A, B]` declares a flat group — groups contain devices, not other groups.
- `start:` opens the single program block. Declarations come before it; exactly one `start:` block per program. (The old `main:` spelling is no longer accepted; see the [spec's entry-keyword row](/spec/sun-language).)
- Commands are **target-first**: `all on`, `A hsv warm`, `A brightness 80`. A target is a declared device or group name, and a group command expands to its member devices at command time, in group declaration order.
- `wait 500ms` pauses. Durations require a unit — `ms`, `s`, or `m`; a bare integer after `wait` is invalid — and are normalized to milliseconds internally.
- `loop 3:` repeats its indented block three times. `loop 0:` never runs its body. Indentation groups the block statements.

Run it yourself with `make run` — see the [Quickstart](./quickstart.md) for exit codes (usage 2, checker/parse 1, both before any device is contacted).

## Groups, briefly

[`groups.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/groups.sun) shows the same declarations with group commands doing the talking:

```sun
@group all = [A, B]
start:
  all on
  all hsv warm
  all brightness 60
```

One line, every member. That's the whole trick — and, honestly, most of why groups exist.

## Wake-up: waits and loops as a routine

[`wake-up.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/wake-up.sun) is a little routine: the light comes on warm, then steps brightness up in stages, with a `wait 500ms` between steps and a `log "awake"` at the end. Each step is a separate statement because Sun v1 has no variables or expressions — what you read is the order it happens in.

## Please note: the infinite loop is manual-only

`loop inf:` repeats its block until the program is interrupted, and Sun examples using it exist for manual use only — clearly marked as such in the repository, and **never** run in automated tests. The finite examples above teach the same loop shape with a count you can reason about. If you write an infinite loop of your own, run it by hand, watch it happily loop forever, and interrupt it when you're done. We speak from experience; the bulb (or the debug printout) does not get bored, but you might.

## What the checker protects you from

Before any device is contacted, the shared semantic checker rejects duplicate names, references to undeclared devices/groups/colours, groups referencing undeclared devices, and out-of-range literals — brightness 0–100, RGB components 0–255, hue 0–360, saturation/value 0–100, device port 1–65535, loop count ≥ 0 or `inf`. Colour temperature has **no agreed numeric range yet** — that's open decision Q1, and this page won't invent one for you. The ranges and checker rules are normative in the [spec's validation section](/spec/sun-language).

## Go deeper

- Normative grammar, token table, ranges, and semantics: the [Sun spec](/spec/sun-language)
- The examples themselves: [`finite.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/finite.sun), [`groups.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/groups.sun), [`wake-up.sun`](https://github.com/WilliammGalvin/apollo/blob/main/apps/interpreter/examples/wake-up.sun)
- Running them: [Quickstart](./quickstart.md)
