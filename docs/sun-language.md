# Sun language

Sun is Apollo's small scene-runner language for smart lights. A Sun program
declares devices, colours, and groups, then runs one sequential `start:`
block of light commands, waits, and loops.

This document is the canonical spec for the target (overhaul) syntax. It is
implemented by the later overhaul tasks (shared lexer/parser/checker,
evaluator, `sun-lsp`, and editor highlighting all mirror this file). The
interpreter grammar migrated to the syntax below in overhaul Task 4
(breaking change; see `CHANGELOG.md` and
`docs/superpowers/plans/2026-12-18-apollo-overhaul.md`, Tasks 3–4). Open
questions that are not yet decided by the project owner are listed at the
end and must not be silently invented by implementers.

## Example

```sun
% comment
@device A [ "10.88.111.62", 9999, "kasa" ]
@color warm = rgb 255 180 80
@group all = [A, B]
start:
  all on
  A hsv warm
  A hsv 120 100 100
  B temp 2700
  wait 500ms
  loop 3:            % (indented block follows)
    A brightness 50
  loop inf:
    all off
```

## Token table

| Kind | Forms | Notes |
|---|---|---|
| Directives | `@device`, `@color`, `@group` | `@` introduces a declaration. Declarations appear before `start:`. |
| Entry keyword | `start:` | Canonical program entry; exactly one `start:` block per program. (`main:` is the old syntax; see Open Decisions.) |
| Keywords | `on`, `off`, `brightness`, `hsv`, `temp`, `wait`, `log`, `loop`, `inf`, `rgb` | Command words and loop/colour keywords. |
| Durations | `<integer><unit>` where unit is `ms`, `s`, or `m` (e.g. `500ms`, `5s`, `1m`) | A unit is required; a bare integer after `wait` is invalid. Durations are normalized to milliseconds internally. |
| Integers | Non-negative decimal literals in declarations and commands; loop counts are non-negative | Range-checked by the semantic checker (below). |
| Strings | Double-quoted, e.g. `"10.88.111.62"`, `"kasa"` | Used for device host and driver name. Escape handling is an open decision (Q5). |
| Identifiers | Device, colour, and group names, e.g. `A`, `warm`, `all` | Targets are device or flat-group names. Case handling is an open decision (Q3). |
| Comments | `%` to end of line | Line comments only. |
| Punctuation | `[` `]` `,` `=` `:` | Brackets/commas in device and group declarations; `=` in `@color`/`@group`; `:` after `start:` and `loop …:`. |
| Indentation | Leading spaces group block statements | Loop bodies are indented blocks. Tab handling is an open decision (Q4). |

Old-syntax tokens (`#device`, `#color`, `main:`) are no longer accepted:
the overhaul migration (Task 4) replaced them with the `@` directives and
`start:` (no `main:` alias unless Q6 selects one).

## Grammar (informal)

```text
program     := declaration* "start:" block
declaration := "@device" IDENT "[" STRING "," INT "," STRING "]"
             | "@color"  IDENT "=" "rgb" INT INT INT
             | "@group"  IDENT "=" "[" IDENT ("," IDENT)* "]"
block       := statement*            (indented under start:/loop)
statement   := target "on"
             | target "off"
             | target "brightness" INT
             | target "hsv" (IDENT | INT INT INT)
             | target "temp" INT
             | "wait" duration
             | "log" STRING
             | "loop" (INT | "inf") ":" block
target      := IDENT                 (a declared device or group name)
duration    := INT ("ms" | "s" | "m")
```

Facts:

- Declarations (`@device` / `@color` / `@group`) precede the single
  `start:` block. Declaration order among themselves is not significant.
- Targets are device names or flat-group names (groups contain devices, not
  other groups).
- Durations require an explicit unit (`ms`, `s`, `m`).
- Loops take a non-negative integer count or `inf`, and nest by indentation.
- RGB (`rgb R G B`) is canonical for `@color` declarations; a named colour
  used in `hsv` converts RGB→HSV at command time. Numeric `hsv` takes three
  integers directly.

## Validation ranges

Enforced by the shared semantic checker before any device is contacted.
A program that fails checking must never reach a device.

| Value | Range |
|---|---|
| Brightness | 0–100 |
| RGB components | 0–255 |
| Hue | 0–360 |
| Saturation / value (HSV) | 0–100 |
| Device port | 1–65535 |
| Loop count | ≥ 0 (or `inf`) |
| Colour temperature | **Open (Q1)** — no agreed numeric range yet; do not invent one |

Checker rules beyond ranges: no duplicate device/group names (one target
namespace), no duplicate colour names, every referenced device/group/colour
must be declared, groups must reference declared devices. Driver-name
validation (static known list vs. runtime-only) is open decision Q9.

## Execution semantics

- Execution is strictly sequential: statements run top to bottom, one at a
  time. There is no parallelism.
- A group command expands to its member devices at command time, in group
  declaration order.
- `wait <duration>` pauses for that duration (normalized to ms).
- `loop <n>:` repeats its indented block `n` times (`loop 0:` never runs its
  body); `loop inf:` repeats until the program is interrupted.
- `log "<text>"` emits a log/message line and changes no device.
- Semantic (checker) errors are fatal before execution: the interpreter
  reports them and exits non-zero; the language server publishes the same
  diagnostics (range, message, severity Error, `source="sun"`).
- Native/device failures during execution are errors, not silent successes.
  Group partial-failure behaviour (recommended: abort on first failure,
  naming the device) is open decision Q8.

## Non-goals (explicit)

Sun v1 is a scene runner, not a general-purpose language. The following are
**not** part of Sun and require a spec amendment here before implementation:

- Scheduling (no daemon, timers-as-triggers, or cron-like scenes)
- REPL / interactive mode
- Variables and expressions (no assignment, arithmetic, or computed values)
- Conditionals (`if`/`else`, sensors, device-state reads)
- Parallel blocks / concurrency
- Named scenes, fades, composite durations (`1m30s`), and `sun --check`
  (post-v1 candidates, listed in the overhaul plan)

## Open decisions

Recorded in the overhaul plan; do not change these without asking the owner:

- Q1 colour-temperature range; Q2 RGB→HSV rounding/hue-360 mapping;
  Q3 identifier/keyword case; Q4 tabs in indentation; Q5 string escapes;
  Q6 `main:` compatibility alias; Q7 duration limits/overflow;
  Q8 group partial failure; Q9 unknown-driver validation.

Task 4 implementation pins (plan conditions, pending owner confirmation
where the question is still open): Q2 rounding is round-to-nearest
(round half up) for saturation/value, hue in [0, 360) with 360 mapping
to 0 — pinned by `apps/interpreter/test/test_sun_color.ml`. Q6: no `main:`
alias (clean break with the `@` migration; the plan retains an alias
only if Q6 selects one). Q11: the CLI is `sun <file.sun>` and there is
no `--check` mode in v1 (post-v1 per the plan). Q8: a group command
aborts on the first failing member, naming the device.
