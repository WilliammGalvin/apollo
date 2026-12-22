# User-facing documentation overhaul Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild the docs site as one portfolio story over three categories with technical depth one click from every claim, per the audited page dispositions.

**Architecture:** Eleven sub-pages in three Docusaurus categories (Start here / Writing Sun / Under the hood), one Diátaxis type per page. Existing pages are split (sun-examples), dissolved (drivers-and-c-interface, apis), or slimmed per the spec's audit; implementation substance moves to README.md and lib/drivers/README.md. Homepage copy/rows only, inside the existing TSX layout.

**Tech Stack:** Docusaurus 3.10 (apps/docs), Markdown pages in repo-root docs/, README.md, `make docs` / `make build` verification.

**Spec:** docs/superpowers/specs/2026-12-22-user-docs-overhaul-design.md

## Global Constraints

- Present-tense product only: no decisions history, previous versions, or future-work framing on user-facing pages. No "old `main:` spelling", no beta/limits callout, no "Sun v1" framing.
- No user-facing API framing: the `apis` page and homepage APIs row are deleted; the OCaml binding is README implementation material.
- Site vs README boundary: run/write/observe/extend → site; assembly internals → README (driver contract stays in lib/drivers/README.md; ABI canonical in lib/core/include/apollo/ headers; rules canonical in docs/sun-language.md).
- docs/sun-language.md is not edited in this plan.
- Clean break: no legacy redirects for deleted/dissolved URLs.
- Examples reuse only checked-in files in apps/interpreter/examples/; outputs captured from real runs, timestamps normalized per the homepage's existing note.
- Copy polish: every page passes the better-writing sweep in the spec before done.
- Verification: `make docs` green (onBrokenLinks: 'throw') after every task; `make build` green at the end.

## Review Focus

- A split page's section is copied to two homes and drifts — expected: exactly one home per block per the spec audit.
- Scheduler/parallel pages restate spec rules in divergent words — expected: observable exhibits only, rules linked to the spec Concurrency section.
- Invented or stale example output undermines the technical-depth goal — expected: every output from a real run of a checked-in example.
- History/version framing creeps back via old prose — expected: zero hits on the Task 6 sweep list outside docs/sun-language.md.
- README becomes a copied reference dump — expected: concise summaries, canonical sources linked.

## Fixed page inventory (ids/slugs used by all tasks)

| File | id / slug | Title | Diataxis |
|---|---|---|---|
| docs/intro.md (existing) | intro / /intro | Apollo overview | explanation |
| docs/quickstart.md (existing) | quickstart / /quickstart | Quickstart | tutorial |
| docs/drivers-and-devices.md (new) | drivers-and-devices / /drivers-and-devices | Drivers & devices | how-to |
| docs/editors.md (existing) | editors / /editors | Editors & LSP | how-to |
| docs/sun-examples.md (existing) | sun-examples / /sun-examples | Write Sun scenes | tutorial |
| docs/groups-waits-loops.md (new) | groups-waits-loops / /groups-waits-loops | Groups, waits & loops | tutorial |
| docs/parallel-scenes.md (new) | parallel-scenes / /parallel-scenes | Parallel scenes | tutorial |
| docs/sun-language.md (existing) | sun-language / /sun-language | Sun language reference | reference |
| docs/architecture.md (existing) | architecture / /architecture | Architecture | explanation |
| docs/scheduler-and-concurrency.md (new) | scheduler-and-concurrency / /scheduler-and-concurrency | Scheduler & concurrency | explanation |
| docs/add-your-own-device.md (new) | add-your-own-device / /add-your-own-device | Add your own device | how-to |

Deleted at the end of their contents' moves: docs/apis.md, docs/drivers-and-c-interface.md.

---

### Task 1: Writing Sun split (sun-examples → three pages)

**Files:**
- Modify: `docs/sun-examples.md` (intro + annotated scene + checker closing section; delete groups/routine/parallel/rules material; delete the `main:` history aside)
- Create: `docs/groups-waits-loops.md`, `docs/parallel-scenes.md` (content per spec dispositions; parallel page shows observable debug-timestamp behavior and links the spec Concurrency section instead of restating rules)
- Modify: `apps/docs/docusaurus.config.ts` include list (add the two new files)

**Interfaces:**
- Consumes: `apps/interpreter/examples/{groups,wake-up,parallel}.sun`
- Produces: ids `groups-waits-loops`, `parallel-scenes` for Tasks 5–6

- [ ] **Step 1:** Rewrite the three pages per spec dispositions, one Diátaxis type (tutorial) each; the infinite-loops section lands in Groups, waits & loops. Copy-polish pass per page.
- [ ] **Step 2:** Verify links: `npm run build -w @apollo/docs` (or `make docs`) — Expected: PASS (no broken links; new pages build even before sidebar wiring).
- [ ] **Step 3:** Commit: `docs: split Write Sun scenes into groups/loops and parallel pages`

### Task 2: Start here pages (overview slim, quickstart slim, Drivers & devices, editors trim)

**Files:**
- Modify: `docs/intro.md` (delete beta/limits callout and link-farm closing; slim to the 60-second explanation that does not duplicate homepage hero copy)
- Modify: `docs/editors.md` (say shared-checker point once; setup pointers unchanged)
- Modify: `docs/quickstart.md` (delete npm step, delete run-the-tests step, delete LD_LIBRARY_PATH detour, move manage-drivers section out; keep prerequisites minus Node, build, run a scene incl. exit codes and loop-inf warning)
- Create: `docs/drivers-and-devices.md` (shipped-driver catalogue: kasa/debug/simulated_plug with endpoint + capability summary; plugins list/verify, devices add/list/show/discover how-to; no-hardware path) sourced from quickstart's manage section + drivers page catalogue table + README CLI facts (verified against `apollo --help` surface in README)
- Modify: `apps/docs/docusaurus.config.ts` include list (add drivers-and-devices)

**Interfaces:**
- Consumes: Task 1 pages (link targets)
- Produces: id `drivers-and-devices`

- [ ] **Step 1:** Rewrite/slim all four pages per spec; copy-polish pass.
- [ ] **Step 2:** `make docs` — Expected: PASS.
- [ ] **Step 3:** Commit: `docs: slim Quickstart, add Drivers & devices page`

### Task 3: Under the hood pages (architecture slim, scheduler exhibit, add-your-own-device)

**Files:**
- Modify: `docs/architecture.md` (responsibility-level layers, follow-one-command centerpiece; strip repo paths and OCaml-layer framing)
- Create: `docs/scheduler-and-concurrency.md` (exhibits from real runs of parallel.sun / in-depth-parallel.sun: FIFO per device, round-robin fairness, settle gaps in timestamps; rules linked to spec)
- Create: `docs/add-your-own-device.md` (plugin-folder journey: assemble folder, `apollo plugins verify`, `apollo devices add`, run a scene; no descriptor dumps)
- Modify: `apps/docs/docusaurus.config.ts` include list (add both new files)

**Interfaces:**
- Consumes: spec Concurrency section (link target, not copy source); `lib/drivers/README.md` (link target for contract)
- Produces: ids `scheduler-and-concurrency`, `add-your-own-device`

- [ ] **Step 1:** Capture any shown output by running the debug driver on the checked-in examples (`make run` equivalents); normalize timestamps per homepage convention.
- [ ] **Step 2:** Rewrite the three pages per spec; copy-polish pass.
- [ ] **Step 3:** `make docs` — Expected: PASS.
- [ ] **Step 4:** Commit: `docs: add scheduler exhibit and Add your own device, slim Architecture`

### Task 4: README absorption and de-duplication

**Files:**
- Modify: `README.md` (add concise implementation sections: OCaml binding role/module map, C ABI headers, scheduler mechanism incl. job lifecycle/worker pool/injectable clock, caller-side embedding steps — each linking canonical headers or lib/drivers/README.md; cut tutorial prose duplicated with the site quickstart, keep shortest-path quick start linking the site)
- Delete: `docs/apis.md`, `docs/drivers-and-c-interface.md` (only after Tasks 2–3 content is in place; grep first for remaining inbound links and repoint them)

**Interfaces:**
- Consumes: Tasks 2–3 pages (link targets)
- Produces: final README; old pages gone

- [ ] **Step 1:** Grep repo (excluding node_modules/build/.docusaurus) for `apis.md`, `drivers-and-c-interface`, `/docs/apis` references; list them before deleting anything.
- [ ] **Step 2:** Expand README per spec; run the grep-removal only when every hit is repointed or intentionally dropped.
- [ ] **Step 3:** `make docs` — Expected: PASS (proves no live broken links to deleted pages).
- [ ] **Step 4:** Commit: `docs: move implementation detail to README, delete APIs and C-interface pages`

### Task 5: IA wiring (sidebar, config, footer, homepage)

**Files:**
- Modify: `apps/docs/sidebars.js` (three categories — Start here, Writing Sun, Under the hood — each `link: {type: 'generated-index', title, description}`; items exactly per the fixed inventory; editors under Start here)
- Modify: `apps/docs/docusaurus.config.ts` (include list = the eleven files only; footer Docs links updated to the new tree)
- Modify: `apps/docs/src/pages/index.tsx` (lede sequenced into the three story beats; entry rows: Quickstart, Parallel scenes, Scheduler & concurrency, Drivers & devices, Add your own device — drop the APIs row; keep hero layout, scene exhibit, and source comment unchanged)

**Interfaces:**
- Consumes: all page ids from Tasks 1–3
- Produces: the final site structure

- [ ] **Step 1:** Rewrite sidebar/config/footer/homepage copy per spec story sequence; copy-polish pass.
- [ ] **Step 2:** `make docs` — Expected: PASS with zero onBrokenLinks errors.
- [ ] **Step 3:** Commit: `docs: wire three-category sidebar and homepage story`

### Task 6: Verification sweep

**Files:**
- Test only; no new files. Fixes from sweep findings land in the owning task's files.

- [ ] **Step 1:** `make build` — Expected: PASS.
- [ ] **Step 2:** `make docs` — Expected: PASS.
- [ ] **Step 3:** Smell/constraint grep over `docs/*.md` + homepage TSX (excluding `docs/sun-language.md` and `docs/superpowers/`): `beta`, `old \`main\``, `Sun v1`, `successfully`, `please note`, `click here`, `APIs` as a page/feature name, `OCaml API` on site pages, `decisions`/`Q1` framing, dangling `see below`. Expected: zero hits; report any hit that is intentional.
- [ ] **Step 4:** Sidebar/config audit: exactly the eleven pages, three categories, no apis/drivers-and-c-interface in include list or sidebar.
- [ ] **Step 5:** Commit: `docs: verification sweep fixes` (only if Step 3–4 produced fixes).
