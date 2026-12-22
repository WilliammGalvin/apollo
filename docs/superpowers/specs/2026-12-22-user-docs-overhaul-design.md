# User-facing documentation overhaul — design

Status: approved direction (owner delegated full control of the audit and
rewrite, 2026-12-22). This doc records the page architecture, the content
audit dispositions, and the constraints. Implementation follows via a plan.

## Intent

The docs site is the front door from the owner's portfolio. Two audiences
arrive: cold visitors who should understand what Apollo is in about two
minutes, and highly technical readers who should quickly see the real
engineering (concurrent scenes with a round-robin job scheduler, a
capability-aware checker, a plugin driver layout). Today the homepage
tells three stories at once, then offers Quickstart / grammar / OCaml API,
and the features are scattered across pages. The overhaul rebuilds the
layout as one story with technical depth one click from every claim, and
audits every existing content block: content stays because it earns its
place for a reader, not because it was there.

## Page architecture (titles only; content follows in later phases)

```
Home ── the story page (apps/docs/src/pages/index.tsx)

├── Start here                      (category, generated-index landing
│   ├── Apollo overview              with custom title/description)
│   ├── Quickstart
│   ├── Drivers & devices
│   └── Editors & LSP
│
├── Writing Sun
│   ├── Write Sun scenes
│   ├── Groups, waits & loops
│   ├── Parallel scenes
│   └── Sun language reference
│
└── Under the hood
    ├── Architecture
    ├── Scheduler & concurrency
    └── Add your own device
```

Shape notes:

- Three categories, eleven sub-pages. Docusaurus collapses a
  single-child category into a link, so no one-page categories.
- Each page carries exactly one Diataxis type (tutorial / how-to /
  reference / explanation). Types are a design-doc tag, never reader-facing
  labels. Category names are reader journeys, not framework terms.
- Category landings use Docusaurus `generated-index` with custom
  title/description, so each landing is a story beat, not a bare card list.

## Hard constraints (owner-settled)

1. **Present-tense product only.** No decisions history, no previous
   versions, no roadmap/future-work anywhere user-facing. Nothing is
   announced as "the only version"; it is simply never undercut. This
   removes the overview's beta/limits callout, "the old `main:` spelling"
   asides, and "Sun v1 has no variables" framing.
2. **No exposed-API framing.** There is no user-facing API product. The
   OCaml binding over `libapollo.so` is an internal caller, not a docs
   topic. The "APIs" page and the homepage's APIs entry row are deleted.
3. **Site vs. README boundary:** if a reader can run it, write it,
   observe it, or extend it as a user, it belongs on the site; if it is
   how the product is assembled inside, it belongs in the README (or
   `lib/drivers/README.md` for the driver contract, which stays there).
4. **The Sun spec stays canonical and whole** at `docs/sun-language.md`
   (settled project rule). This overhaul does not edit it. New pages link
   to spec sections as the rulebook and never restate rules in a way that
   can drift. The spec's own Decisions/Non-goals sections are not surfaced
   or linked from user pages; changing the spec itself needs a separate
   amendment and is out of scope here.
5. **Clean break — no legacy support** (owner, 2026-12-22). Old URLs for
   deleted or dissolved pages simply go away; no redirects are created.
   `onBrokenLinks: 'throw'` still applies to links *within* the rebuilt
   site. `docs/superpowers/` stays unpublished.
6. Docs verification is `make docs` (the site deliberately sits outside
   `make test`), plus `make build` staying green. The copy-polish sweep
   above is part of Phase 4 verification.

## Builder-check resolutions (2026-12-22)

- **Category landings:** `generated-index` with custom title/description
  only. "Story beat" means that metadata plus the child cards — no
  authored landing documents, no MDX bodies.
- **Redirects:** none. The owner explicitly waived legacy support —
  deleted/dissolved URLs (`/docs/apis`, `/docs/drivers-and-c-interface`)
  are gone, with no redirect files. (The pre-existing
  `/spec/sun-language` static redirect is unrelated and untouched.)
- **Example provenance:** reuse only existing checked-in `.sun` examples
  (`apps/interpreter/examples/`). Any output shown is captured from a
  real run; timestamps normalized the way the homepage already does, with
  its existing "exact milliseconds can differ" note. No invented scenes
  or outputs. Homepage hand-duplicated TSX stays, with its source
  comment; fixing drift by generation is out of scope.
- **README absorption depth:** concise summaries with links, not copied
  reference. Canonical sources: ABI details → headers under
  `lib/core/include/apollo/`; driver contract → `lib/drivers/README.md`;
  language/scheduler rules → the spec. README orients and links.
- **Homepage scope:** copy and entry-row data only, inside the existing
  hero + rows layout. No new TSX sections or CSS in this overhaul.

## Copy polish (acceptance requirement)

Every rewritten page passes a `better-writing` + `technical-documentation`
sweep before it is done: no AI-smell patterns (nominalized headings,
throat-clearing openers, triadic stacking, repeated points, history
asides, filler that does no work); one noun per concept across all pages
(scene / driver / device / command); sentence-case titles applied
uniformly; links descriptive out of context; every feature claim
traceable to verified behaviour. The owner's deliberate homepage voice
stays; polish removes accidental genericism. Phase 4 includes a grep
sweep for the smell patterns across the finished pages.

## Content audit — disposition of everything that exists today

Rule applied to every block: keep only if a named reader needs it on that
page, in that form. Diataxis type given per destination page.

### Homepage (`apps/docs/src/pages/index.tsx`) — explanation/story

- **Keep, tighten:** hero hook and the finite scene + debug output exhibit
  (the single best proof object in the docs).
- **Rewrite:** the lede carries three stories (scenes / drivers / plugins);
  sequence them instead of stacking them.
- **Delete:** the "APIs — OCaml API over the C core" entry row. Replacement
  rows come from the new story beats (scheduler exhibit, shipped drivers).
- **Note (content phase):** the scene markup is hand-duplicated in TSX and
  can drift from `finite.sun`; keep the comment that records its source.

### `docs/intro.md` → Apollo overview (Start here) — explanation

- **Delete:** "Two limits to know about" + beta version callout (constraint 1).
- **Delete:** the closing link-farm paragraph; navigation belongs to
  sidebars/category landings.
- **Keep, slim:** what Apollo is, capabilities idea, three shipped drivers
  pointer, no-hardware-needed promise, "where to start" trio. Must not
  duplicate the homepage hero copy — overview is the 60-second prose
  version, homepage is the visual one.
- **Move:** driver/plugin "how to add your own" detail → Add your own device.

### `docs/quickstart.md` → Quickstart (Start here) — tutorial

- **Delete:** `npm install` step. Node/npm is only for this docs site, not
  for building or running Apollo; its presence in a first-scene tutorial
  is wrong.
- **Delete (to README):** "Run the tests" step. Running the test suites is
  contributor work, not a step toward a first scene.
- **Move:** "Manage drivers and devices" (plugins list/verify, devices
  add/list/discover, bulb-troubleshooting) → Drivers & devices. The
  quickstart keeps only `make run` + running your own scene file.
- **Keep, shorten:** prerequisites (drop Node), build, run a scene, exit
  codes (the tutorial's "verify success" step), the `loop inf:` warning.
- **Delete:** the `LD_LIBRARY_PATH`/built-binary detour detail belongs in
  the README quick-start; the tutorial should use one path to success.

### `docs/sun-examples.md` → split across Writing Sun — tutorial

- → **Write Sun scenes:** intro, annotated finite scene, declarations,
  inline vs registered devices explanation. Delete the "`main:` is not
  accepted" history aside (constraint 1).
- → **Groups, waits & loops:** groups section, wake-up routine.
  Rephrase "Sun v1 has no variables" to a present-tense fact.
- → **Parallel scenes:** the parallel example and the debug-timestamp
  walkthrough (observable behavior only).
- → **Sun language reference (by link, not copy):** the rules paragraph
  (submission order, cancellation, exit 130) currently restated in the
  parallel section. The tutorial shows; the spec states.
- → **Write Sun scenes, closing section:** "What the checker rejects"
  content (owner decision: folded back in, no separate page). Retitle in
  prose naturally; the content itself (declared ranges, undeclared
  verbs, endpoint kinds) stays — it is a headline safety feature.
- Infinite loops section: keep with Parallel scenes or Write Sun scenes
  (builder's call in the plan; it is one short section).

### `docs/sun-language.md` → Sun language reference (Writing Sun) — reference

- **Untouched** (constraint 4). Pure reference already; the one page in
  the tree whose Diataxis type is unambiguous.

### `docs/architecture.md` → Architecture (Under the hood) — explanation

- **Keep as one page:** layer diagram, layer table meaning, "follow one
  command" as centerpiece, try-with-no-hardware pointer. Do not split.
- **Simplify for the site:** the table's repo paths and the OCaml-layer
  framing are implementation; site version describes responsibilities
  (drivers → C core → apps) without paths or binding detail. Detail goes
  to the README's existing component table (it already has paths).

### Scheduler content (from `docs/drivers-and-c-interface.md` §Scheduler,
### spec Concurrency, README) → Scheduler & concurrency — explanation exhibit

- **Keep on site (observable):** per-device FIFO/no-overlap, round-robin
  fairness, settle gaps visible in debug timestamps, `parallel:`
  fork-join behavior — as exhibits with scenes/output, linking the spec
  for exact rules.
- **Move to README (mechanism):** job handle lifecycle
  (submit/await/poll/cancel/release), worker pool sizing, injectable
  clock, queued-only cancellation mechanics.

### `docs/drivers-and-c-interface.md` → dissolved

Its content splits three ways; the page does not survive:

- → **Drivers & devices (Start here, how-to):** the shipped drivers
  (Kasa/debug/simulated plug) as a catalogue a user chooses from, plus
  plugins list/verify/discover usage.
- → **Add your own device (Under the hood, how-to):** the user journey —
  plugin folder (`driver.sun` + library), verify, register a device, run
  a scene. No descriptor struct dumps.
- → **README + `lib/drivers/README.md` (implementation):** the C ABI
  surface (`driver.h` descriptor, capability schema, connector lifecycle,
  `driver_util.h`), manifest↔descriptor agreement mechanics, the
  caller-side embedding steps (registry → open → invoke → close), and
  threading-lane internals beyond their observable meaning.
- → **Delete:** "Build your own API on top" and "The API Apollo ships"
  sections as site content (constraint 2); their substance (how to link
  libapollo and call from another language via FFI) is README material
  for embedders, with the OCaml binding described there as the shipped
  example caller.

### `docs/apis.md` → deleted as a page; substance → README

- OCaml module surface (function list, result translation, typed
  wrappers) → README implementation section.
- "One client uses the C core" framing dies with the page (constraint 2).

### `docs/editors.md` → Editors & LSP (Start here) — how-to

- **Keep:** what the server gives you, VS Code and Neovim setup pointers.
- **Trim:** the shared-checker point is made three times; say it once.
- Move is the only structural change (was under "Under the hood").

### README.md — implementation home (site's spillover, plus its own audit)

README keeps its contributor/developer role; it absorbs the implementation
material above and sheds duplication of site tutorials:

- **Keep/expand (implementation):** component table; how-it-works with the
  as-built layer chain; OCaml binding's role and module map; C ABI headers;
  scheduler mechanism; caller-side embedding steps; test/build commands.
- **Keep short:** its own quick-start (shortest path to a working result,
  linking the site Quickstart instead of repeating exit codes and the
  `LD_LIBRARY_PATH` detour in three places).
- **Delete:** duplicated tutorial prose currently repeated in both README
  and quickstart (exit-code lists, debug-driver explanations) — one home
  each, linked.

## Homepage story sequence (content phase, architecture fixed here)

Hero (hook + scene/output exhibit) → the three beats in order:
(1) write a scene, (2) a driver speaks your device's language,
(3) new hardware is a plugin folder — each with one proof point and a
link into the tree (Parallel scenes / Scheduler exhibit; Drivers &
devices; Add your own device) → pick-a-starting-point rows drawn only
from Start here / Writing Sun. No APIs row, no reference-dump row.

## Phases

1. **IA migration:** new files/slugs for split pages, sidebar rewrite with
   generated-index category landings, config `include` list update,
   homepage entry-row changes. No redirects (clean break). Site builds.
2. **Page rewrites** in tree order, one Diataxis type per page, per the
   dispositions above. Spec file untouched.
3. **README absorption:** implementation sections land; duplicated
   tutorial prose removed; site pages link out, never copy rules.
4. **Verification:** `make docs` green (broken links throw), sidebar/config
   contains exactly the new tree, `make build` green, and a
   constraint sweep: no APIs page in sidebar/config, no version-history
   or future-work framing on user pages, no legacy redirect files added.

## Non-goals

- Editing `docs/sun-language.md` (separate amendment if ever wanted).
- New features, new drivers, or product changes of any kind.
- i18n, blog, or hosting changes.
- Translating the spec or splitting it into sub-pages.
