---
id: sun-language
title: Sun language reference
slug: /sun-language
---

# Sun language reference

Sun is Apollo's scene language for devices. A program declares
devices, colors, and groups, then runs one `start:` block of
commands, waits, loops, and parallel branches, in order.
Commands name capabilities (`on`, `brightness`, `hsv`, `temp`). A
driver translates each capability into its device's protocol. The
examples below use lights, but the rules are stated for devices
generally. A verb is valid only when the target device's driver
declares that capability.

Use this page for the exact rules: what text the lexer accepts, what
grammar a program must follow, which values are in range, and what
execution does.

## Example

```sun title="example.sun"
% comment
@device A using "debug"
@device B using "debug"
@device kitchen_bulb   % registered with `apollo devices add`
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
| Directives | `@device`, `@color`, `@group` | `@` starts a declaration. Declarations come before `start:`. |
| Entry keyword | `start:` | Exactly one `start:` block per program. |
| Keywords | `on`, `off`, `brightness`, `hsv`, `temp`, `wait`, `log`, `loop`, `parallel`, `inf`, `rgb`, `using`, `address`, `id`, `port`, `settle` | Command words, loop and color keywords, and `@device` option keywords. |
| Durations | `<integer><unit>`, where the unit is `ms`, `s`, or `m` (for example `500ms`, `5s`, `1m`) | A unit is required. A bare integer after `wait` is invalid. Durations are converted to milliseconds. |
| Integers | Non-negative decimal literals in declarations and commands; loop counts are non-negative | Range-checked after parsing; see Validation ranges. |
| Strings | Double-quoted, for example `"10.88.111.62"`, `"kasa"` | Used for device addresses, ids, and driver names. See the escape rules under Lexical grammar. |
| Identifiers | Device, color, and group names, for example `A`, `warm`, `all` | Targets are device or flat-group names. Keywords are case-insensitive; identifier case is preserved and matters, so `A` and `a` are different names. |
| Comments | `%` to end of line | Line comments only. |
| Punctuation | `[` `]` `,` `=` `:` | Brackets and commas in device and group declarations; `=` in `@color` and `@group`; `:` after `start:`, `loop …:` and `parallel:`. |
| Indentation | Leading spaces group block statements | Loop bodies are indented blocks. A tab advances to the next multiple-of-8 column. |

Sun has no `#` directives and no `main:` entry: declarations use `@`,
and the entry block is `start:`.

## Formal grammar

Sun has two levels. Lexical rules turn characters into tokens,
including indentation. Syntactic rules turn tokens into a program.
Range limits and name rules are checked after parsing; see Validation
ranges and the static constraints below.

### Lexical grammar

Matching is longest-match. On each line, spaces between tokens are
skipped. A `%` starts a comment that runs to end of line; a comment-only
line counts as a blank line. Blank lines are ignored everywhere.

```text title="Lexical grammar"
letter      := "a" .. "z" | "A" .. "Z"
digit       := "0" .. "9"
word-char   := letter | "_" | digit | "." | "-"

token       := "@" | "=" | "[" | "]" | "," | ":"
             | keyword | STRING | DURATION | INT | IDENT
keyword     := "device" | "color" | "group" | "start" | "loop" | "parallel" | "inf"
             | "rgb" | "log" | "wait" | "on" | "off"
             | "brightness" | "hsv" | "temp"
             | "using" | "address" | "id" | "port" | "settle"
STRING      := '"' { <any character except '"'> } '"'
DURATION    := digit+ ("ms" | "s" | "m")
INT         := digit+
IDENT       := word-char+        (classified as below)
```

A maximal run of `word-char` characters is classified in this order: a
run of digits only is an `INT`; digits followed by `ms`, `s`, or `m`
(and nothing else) is a `DURATION`, converted to milliseconds
(`n` = `n` ms, `n"s"` = `n * 1000` ms, `n"m"` = `n * 60000` ms); a run
matching a keyword, case-insensitively, is that keyword; anything else
is an `IDENT`.

That classification means a few things in practice:
`120min` is a single `IDENT`, not a duration; identifiers may start
with a digit, `_`, or `.` (for example `my.light`); keyword case does
not matter (`START` and `Brightness` are keywords), but identifier
case is preserved and significant (`A` and `a` are different names).

Strings support the backslash escapes `\"`, `\\`, `\n`, `\t`, and
`\r`. Any other escaped character is a lexer error. Strings are
single-line: a literal newline before the closing quote is an
unterminated-string error.

Indentation is significant and Python-style. The block structure comes
from leading whitespace: increasing the indentation of a non-blank
line emits a newline plus an indent marker, decreasing it emits dedent
markers, and equal indentation emits a newline. `start:` and
`loop ...:` headers must be followed by a more-indented block. A tab
in leading whitespace advances the indentation count to the next
multiple of 8, wherever it appears.

Any character outside the token rules is a lexer error. There is no
negative literal. Tabs and carriage returns between tokens are
whitespace and are skipped.

### Syntactic grammar

Terminals in quotes are tokens; `eol` is the end-of-line boundary
(including any indent or dedent markers). Declarations and statements
are line-oriented; blank lines may appear between them.

```text title="Syntactic grammar"
program        := { declaration } start-block
declaration    := device-decl | color-decl | group-decl

device-decl    := "@" "device" IDENT eol                            (registered reference)
                  | "@" "device" IDENT "using" STRING device-opts eol (inline)
device-opts    := [ ("address" STRING | "id" STRING) ] [ "port" INT ] [ "settle" DURATION ]
color-decl     := "@" "color" IDENT "=" "rgb" INT INT INT eol
group-decl     := "@" "group" IDENT "=" "[" IDENT { "," IDENT } "]" eol

start-block    := "start:" eol indent block dedent
block          := statement { eol statement }        (non-empty)
statement      := "log" STRING
                | "wait" DURATION
                | target "on"
                | target "off"
                | target "brightness" INT
                | target "hsv" (IDENT | INT INT INT)
                | target "temp" INT
                | "loop" (INT | "inf") ":" eol indent block dedent
                | "parallel:" eol indent block dedent
target         := IDENT
```

In words: a program is zero or more declarations, then one `start:`,
a non-empty indented block, and the end of input. The same applies to
every loop body: a block must contain at least one statement.

Static constraints, enforced by the shared checker rather than the
grammar:

- Device and group names share one target namespace: no duplicates
  within it. Color names form a separate namespace: no duplicate color
  names, but a color may share its name with a device or group.
- Every target, group member, and named color must be declared
  somewhere in the program. Declaration order is not significant.
- Group members are devices declared in the program, each at most
  once. Groups are flat; a group name is not a valid member.
- Driver names in an inline `@device` must be among the drivers
  discovered from plugin manifests (`apollo plugins list`); there is
  no hard-coded driver list. A registered reference must name a
  device in `devices.sun` (see Device registry below), and that
  device's driver must be discovered and valid. Otherwise checking
  fails before any device is contacted, naming the plugin problem.
- An inline `@device` name may not collide with a registered device
  name. Endpoint requirements follow the driver's manifest: an
  `address` is required for `tcp-host` drivers, an `id` for `id`
  drivers, and neither is allowed for `none` drivers.
- Numeric ranges are as listed under Validation ranges, except that
  command-argument ranges (brightness, hsv, temp, power) are the
  *driver-declared* capability ranges from its manifest, and a verb
  whose capability the device's driver does not declare is a
  compile error. Color temperature is 1800–10000 for the bundled
  drivers.

`@color` declarations use `rgb R G B`. A named color used in `hsv`
converts RGB→HSV (round half up); the checker validates the
converted values against the driver's declared `hsv` ranges before
anything runs. A numeric `hsv` command takes three integers
directly.

## Validation ranges

The shared semantic checker enforces ranges before any device is
contacted. A program that fails checking never reaches a device.

Command arguments (brightness, hue/saturation/value, color
temperature, power) are checked against the *driver-declared
capability ranges* from its manifest, and a verb whose capability
the driver does not declare is a compile error. The ranges in the
table for those values are the bundled light drivers' declarations.
Literal ranges the checker enforces for every driver are RGB
components 0–255, device port 1–65535, and loop count ≥ 0 (or `inf`).

| Value | Range (bundled light drivers) |
|---|---|
| Brightness | 0–100 |
| RGB components | 0–255 |
| Hue | 0–360 |
| Saturation / value (HSV) | 0–100 |
| Device port | 1–65535 |
| Loop count | ≥ 0 (or `inf`) |
| Color temperature | 1800–10000 |

Beyond ranges, the checker rejects duplicate device or group names
(one target namespace) and duplicate color names (a separate
namespace). Every referenced device, group, and color must be
declared, groups must reference declared devices, inline driver
names must be discovered drivers, and registered references must
resolve in the device registry. At runtime the loader also
re-validates each plugin's descriptor against its manifest and
refuses a mismatched plugin; a previous `apollo plugins verify`
result is never trusted by `apollo run`.

## Execution semantics

- Statements run top to bottom, one at a time, unless they are inside
  a `parallel:` block (below).
- A group command expands to its member devices at command time, in
  group declaration order.
- Statements inside a `parallel:` block run concurrently. See
  [Concurrency](#concurrency) for branch, scheduler, settle, and
  failure rules.
- `wait <duration>` pauses for that duration, converted to
  milliseconds.
- `loop <n>:` repeats its indented block `n` times. `loop 0:` never
  runs its body. `loop inf:` repeats until the program is interrupted.
  Loops nest by indentation.
- `log "<text>"` prints its text and changes no device.
- Checker errors stop the program before it runs: the interpreter
  reports them and exits non-zero; the language server publishes the
  same diagnostics (range, message, severity Error, `source="sun"`).
- A device command resolves scene declaration → registry entry →
  manifest defaults → driver `create`. Registered-reference scenes
  contain no host/port/driver text; the inline form
  (`@device A using "debug"`) remains for one-offs and tests.
- Device failures during execution are errors, not silent successes.
  A group command aborts on the first failing member and names the
  device.

## Concurrency

Sun is sequential by default. A `parallel:` block is the one place
where statements run at the same time:

```sun
@device A using "debug"
@device B using "debug"
start:
  parallel:
    A on
    loop 3:
      B brightness 50
      wait 100ms
  log "done"
  A off
```

`parallel:` is fork-join. Each top-level statement in the indented
block is a branch, running concurrently on its own thread; the
statements inside a branch still run sequentially. The block
completes when every branch completes — the slowest branch sets the
join time — then sequential execution resumes after the block, so
`log "done"` above prints only after both branches finish.
`parallel:` blocks nest: a nested block inside a branch forks again
each time the branch reaches it. `wait` pauses only its own branch.
A `loop inf:` branch is permitted; such a block then joins only via
error or interrupt.

Every device command, sequential or parallel, goes through the C
scheduler as a job:

| Situation | Rule |
|---|---|
| Two jobs for the same device | Run FIFO and never overlap, even from different branches |
| Jobs for different devices | Run concurrently; ready devices are served round-robin |
| A group command inside a branch | Submits all member jobs, then awaits them all |
| A group command outside `parallel:` | Members run one at a time in declaration order (submit, await, next) |
| After a capability job completes | The device's next job waits until `last completion + max(previous capability settle, device settle)`; no gate before the first job. A gated device never blocks ready ones |
| First error in any branch | Cancels that branch's and the block's queued jobs, lets running jobs finish, names the device, and aborts the whole program. Execution does not continue after the block |
| Interrupt (`SIGINT`) | Cancels queued jobs, wakes branch sleeps, awaits running jobs, and exits with status 130 |

Settle is the minimum gap *after* a capability's job completes
successfully. Two branches may therefore target the same device:
their jobs serialize in submission order, and the settle gate spaces
them out without holding up jobs on other devices. See
[Scheduler & concurrency](./scheduler-and-concurrency.md) for these
rules at work in a running scene.

## Non-goals

Sun v1 is a scene runner, not a general-purpose language. The
following are not part of Sun, and each needs a change to this page
before it can be implemented:

- Scheduling (no daemon, timers as triggers, or cron-like scenes)
- REPL or interactive mode
- Variables and expressions (no assignment, arithmetic, or computed values)
- Conditionals (`if`/`else`, sensors, device-state reads)
- Named scenes, fades, composite durations (`1m30s`), and a `--check` mode

## Device registry and driver manifests

Two declarative formats share the Sun lexer (they are not scenes:
no `start:` block). They are external configuration, managed with
the `apollo` CLI.

A driver manifest (`driver.sun`, one per plugin folder) declares
the driver name (which must equal the folder name), its shared
library, endpoint kind, default port, threading, and capabilities
with argument ranges and per-capability settle times:

```text
@driver kasa
@plugin "libapollo_kasa.so"
@abi 1
@endpoint tcp-host
@default-port 9999
@threading per-device
@capability power 0 1 settle 0ms
@capability brightness 0 100 settle 100ms
```

The device registry (`~/.config/apollo/devices.sun`, or
`$XDG_CONFIG_HOME/apollo/devices.sun`) registers logical devices
once; scenes then name them with `@device NAME`:

```text
@device kitchen_bulb using "kasa" address "10.88.111.62"
@device desk_lamp using "hue" id "bridge-1/living-room"
@timing kitchen_bulb settle 800ms
```

`apollo devices add|list|show` manages this file (atomic writes;
duplicate names rejected), `apollo devices discover` prints
candidates a driver reports (the debug driver returns one simulated
candidate) without registering anything, and `apollo plugins
list|verify` inspects drivers. Resolution order is: scene
declaration, then registry entry, then manifest defaults
(default port), then the driver. A `@timing` settle on the device
definition is the device's settle floor on top of capability
settle; there are no scene-level timing overrides in v1.

## Decisions (Q1–Q15)

These points are settled. Changing one means changing this page first,
so the language, the tools, and this reference stay in step.

- **Q1** Color temperature: 1800–10000.
- **Q2** RGB→HSV: round half up for saturation and value; hue in
  [0, 360), with 360 mapping to 0.
- **Q3** Case: keywords case-insensitive; identifier case preserved
  and significant.
- **Q4** Tabs: Python-style: a tab in leading whitespace advances to
  the next multiple-of-8 column.
- **Q5** String escapes: `\"`, `\\`, `\n`, `\t`, `\r` only; strings
  are single-line.
- **Q6** No `main:` alias; `start:` only.
- **Q7** Durations: no fixed cap; literals or automatic normalization
  that would overflow the implementation integer are rejected.
- **Q8** Group partial failure: abort on the first failing member,
  naming the device.
- **Q9** Unknown drivers: validation against the discovered driver
  set from plugin manifests (`driver.sun`); the checker is
  capability-aware and `apollo run` re-validates descriptors against
  manifests at runtime.
- **Q10** Configuration: registered devices in `devices.sun` are
  external configuration (general imports are not part of Sun).
  Scenes may reference registered devices by name or declare inline
  one-off devices.
- **Q11** CLI: `apollo run <file.sun>`; `sun` is the script file
  extension. There is no `--check` mode.
- **Q12** npm: root workspaces, `@apollo/<name>` packages; the only
  workspace package is `@apollo/docs` (the documentation site).
- **Q13/Q15** Interfaces: Sun has no HTTP API, no dashboard URL, and
  no HTTP status contract. The interfaces are the `apollo` CLI, the
  C/OCaml APIs, and `sun-lsp`.
- **Q14** License holder: William Galvin (2026), MIT.
