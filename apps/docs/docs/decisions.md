---
id: decisions
title: Decisions
slug: /decisions
---

# Decisions

Good projects say what's decided, what's merely pinned for now, and what's still open — out loud, on one page. Apollo's open questions are numbered Q1–Q15 in the overhaul plan, and [`AGENTS.md`](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md) forbids silently deciding any of them. This page reports their status exactly as the sources record it: nothing here is presented as settled beyond what `AGENTS.md` and the [Sun spec](/spec/sun-language) actually say.

## What's decided

- **Q12, npm integration** — root npm workspaces (`apps/dashboard`, `lib/typescript`, and now `apps/docs`); packages named `@apollo/<name>`, versioned to match the release (`1.0.0-beta.1`). The Go module path was reconciled for the beta release: `apps/server/go.mod` is now `github.com/williammgalvin/apollo/apps/server`.
- **Q13, dashboard API URL** — `VITE_APOLLO_API_URL` when set, otherwise `http://localhost:8080/api`.
- **Q14, license holder** — recorded in `AGENTS.md`'s metadata debt: the MIT `LICENSE.md` names William Galvin (2026), per repo hints.

## What's pinned in implementation, pending owner confirmation

These behaviors are pinned in the current implementation — the spec's own words are "pinned in implementation, pending owner confirmation" where the question is still open — and none of them should be read as the owner having settled the underlying question:

- **Q2, RGB→HSV rounding** — pinned in implementation, pending owner confirmation: round-to-nearest (round half up) for saturation/value, hue in [0, 360) with 360 mapping to 0, pinned by `apps/interpreter/test/test_sun_color.ml`.
- **Q6, `main:` alias** — pinned in implementation, pending owner confirmation: no `main:` alias; a clean break with the `@`/`start:` migration. The old `#`/`main:` syntax is no longer accepted.
- **Q8, group partial failure** — pinned in implementation, pending owner confirmation: a group command aborts on the first failing member, naming the device.
- **Q11, CLI naming / `--check`** — pinned in implementation, pending owner confirmation: the CLI is `sun <file.sun>` (usage errors exit 2; checker/parse errors exit 1 before any device is contacted), and there is no `--check` mode in v1.
- **Q3, identifier case** — pinned in implementation, pending owner confirmation: keywords are matched case-insensitively; identifier case is preserved and significant (`A` and `a` are different names).
- **Q4, tabs** — pinned in implementation, pending owner confirmation: only spaces indent; tabs are skipped characters with no indentation effect.
- **Q5, string escapes** — pinned in implementation, pending owner confirmation: strings have no escapes; the next `"` ends a string (strings may span lines).
- **Q9, unknown-driver validation** — pinned in implementation, pending owner confirmation: driver names are validated statically against the known set {`kasa`, `debug`}.

## What's still open

- **Q1, colour-temperature range** — no agreed numeric range yet. The temperature range is still an open question — we'd rather tell you than invent one. The HTTP endpoint and the TypeScript client check integerness only, and the [APIs](./apis.md) page shows it that way.
- **Q7, duration limits** — duration limits and overflow behaviour are an open decision.
- **Q10, config evolution** — how configuration evolves beyond literal device declarations is an open decision.
- **Q15, HTTP validation status codes** — `400` on missing/non-integer/out-of-range numeric params, `502` on native device-command failure (with `404` on an unknown device), implemented since Task 7; `AGENTS.md` still lists Q15 among the ask-before-changing items, so treat the codes as the current contract, not a settled-for-all-time one.

This list follows the ask-before-changing list in [`AGENTS.md`](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md) and the open-decisions section of the [Sun spec](/spec/sun-language). The [overhaul plan](https://github.com/WilliammGalvin/apollo/blob/main/docs/superpowers/plans/2026-12-18-apollo-overhaul.md) carries the full Q1–Q15 text.

## Post-v1 candidates: future work, not promises

Named scenes, fades, `sun --check`, composite durations, parallel blocks, and scheduling/REPL are post-v1 candidates listed in the plan. Each needs a spec amendment in `docs/sun-language.md` first — they're named here so nobody mistakes their absence for an oversight, or their mention for a commitment.

## Release state, honestly

The current release is `1.0.0-beta.1` (every package versioned to match; the VS Code extension uses numeric `1.0.0`), and the release-artifact checklist lives in [`CHANGELOG.md`](https://github.com/WilliammGalvin/apollo/blob/main/CHANGELOG.md).

## Go deeper

- Ask-before-changing list and recorded decisions: [`AGENTS.md`](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md)
- Open decisions as the spec records them: the [Sun spec's open decisions](/spec/sun-language)
- Full overhaul plan with Q1–Q15: [`docs/superpowers/plans/2026-12-18-apollo-overhaul.md`](https://github.com/WilliammGalvin/apollo/blob/main/docs/superpowers/plans/2026-12-18-apollo-overhaul.md)
