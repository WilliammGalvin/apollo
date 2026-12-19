---
id: decisions
title: Decisions
slug: /decisions
---

# Decisions

Apollo's overhaul questions are numbered Q1–Q15 in the overhaul plan. All of them were decided by the owner on 2026-12-19; this page records the outcomes exactly as the [Sun spec](/spec/sun-language) records them. Changing any of them is a spec amendment.

## What's decided

- **Q1, colour-temperature range** — 1800–10000. Enforced by the Sun checker, the HTTP server, the TypeScript client, and the dashboard alike.
- **Q2, RGB→HSV rounding** — round-to-nearest (round half up) for saturation/value, hue in [0, 360) with 360 mapping to 0, pinned by `apps/interpreter/test/test_sun_color.ml`.
- **Q3, identifier case** — keywords are matched case-insensitively; identifier case is preserved and significant (`A` and `a` are different names).
- **Q4, tabs** — Python-style: a tab in leading whitespace advances the indentation count to the next multiple of 8.
- **Q5, string escapes** — strings support `\"`, `\\`, `\n`, `\t`, and `\r`; any other escape is an error, and strings are single-line.
- **Q6, `main:` alias** — no alias; a clean break with the `@`/`start:` migration. The old `#`/`main:` syntax is rejected.
- **Q7, duration limits** — no fixed cap; literals or normalization that would overflow the implementation integer are rejected.
- **Q8, group partial failure** — a group command aborts on the first failing member, naming the device.
- **Q9, unknown-driver validation** — static: driver names are validated against the known set {`kasa`, `debug`} before any device is contacted.
- **Q10, config evolution** — literal declarations in the script only (v1); external configuration would be a post-v1 spec amendment.
- **Q11, CLI naming / `--check`** — the CLI is `sun <file.sun>` (usage errors exit 2; checker/parse errors exit 1 before any device is contacted), and there is no `--check` mode in v1.
- **Q12, npm integration** — root npm workspaces (`apps/dashboard`, `lib/typescript`, and now `apps/docs`); packages named `@apollo/<name>`, versioned to match the release (`1.0.0-beta.1`). The Go module path was reconciled for the beta release: `apps/server/go.mod` is now `github.com/williammgalvin/apollo/apps/server`.
- **Q13, dashboard API URL** — `VITE_APOLLO_API_URL` when set, otherwise `http://localhost:8080/api`.
- **Q14, license holder** — recorded in `AGENTS.md`'s metadata debt: the MIT `LICENSE.md` names William Galvin (2026), per repo hints.
- **Q15, HTTP validation status codes** — `400` on missing/non-integer/out-of-range numeric params, `404` on unknown device, `502` on native device-command failure.

One further lexer decision from the same review: unrecognized characters are lexer errors rather than being silently skipped (there is no negative literal; old-syntax `#` is rejected by the lexer).

## Post-v1 candidates: future work, not promises

Named scenes, fades, `sun --check`, composite durations, parallel blocks, external configuration (Q10), and scheduling/REPL are post-v1 candidates listed in the plan. Each needs a spec amendment in `docs/sun-language.md` first — they're named here so nobody mistakes their absence for an oversight, or their mention for a commitment.

## Release state, honestly

The current release is `1.0.0-beta.1` (every package versioned to match; the VS Code extension uses numeric `1.0.0`), and the release-artifact checklist lives in [`CHANGELOG.md`](https://github.com/WilliammGalvin/apollo/blob/main/CHANGELOG.md).

## Go deeper

- Recorded decisions and contributor rules: [`AGENTS.md`](https://github.com/WilliammGalvin/apollo/blob/main/AGENTS.md)
- Decisions as the spec records them: the [Sun spec's decisions section](/spec/sun-language)
- Full overhaul plan with Q1–Q15: [`docs/superpowers/plans/2026-12-18-apollo-overhaul.md`](https://github.com/WilliammGalvin/apollo/blob/main/docs/superpowers/plans/2026-12-18-apollo-overhaul.md)
