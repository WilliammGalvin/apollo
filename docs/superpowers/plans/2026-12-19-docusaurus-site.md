# Apollo Docusaurus Site Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a Docusaurus documentation site to Apollo that reads well as a portfolio piece — a coherent, welcoming tour for readers meeting the project for the first time — while remaining a practical manual for readers who want to build, run, and script lights with it, and serves the canonical Sun spec verbatim without forking any normative content.

**Architecture:** A new npm-workspace package `@apollo/docs` at `apps/docs` builds a Docusaurus site with two docs instances: the classic preset’s default instance serves site-authored presentation pages from `apps/docs/docs`, organized as one narrative (welcome → quickstart → Sun in practice → architecture → APIs → editors → decisions) with a learner path and a user path through the same pages, and a second `@docusaurus/plugin-content-docs` instance (`id: 'spec'`) serves `docs/sun-language.md` directly from the repo’s canonical path. Root `README.md`, `AGENTS.md`, and `docs/sun-language.md` remain the sources of truth; the site tells the story, summarizes, and links to them, never restates them as competing authority.

**Tech Stack:** Docusaurus (`@docusaurus/preset-classic`, `@docusaurus/plugin-content-docs`), React, TypeScript, npm workspaces (Node.js 20+).

**Spec:** `AGENTS.md` (layered architecture, recorded decisions, ask-before-changing list), `README.md` (current structure/API/build truth), `docs/sun-language.md` (canonical Sun spec), and `docs/superpowers/plans/2026-12-18-apollo-overhaul.md` (contracts and open decisions Q1–Q15). This plan implements adding the site those documents describe the project as having.

## Global Constraints

- Layers are strict: **drivers → C interface → OCaml/TypeScript APIs → apps** (`AGENTS.md:9-10`). The docs site is a presentation consumer of documentation only; it must not duplicate FFI, endpoint, or driver logic, and needs no API dependency.
- Canonical-document ownership is unchanged: Sun spec in `docs/sun-language.md` (`AGENTS.md:38`), contributor rules in `AGENTS.md`, project overview/build/API truth in `README.md`. Site pages link to these; they do not replace them.
- The site serves two audiences in one narrative: readers learning about Apollo (what it is, how the pieces fit, why it is built this way) and readers using Apollo (prerequisites, exact commands, integration details). Every page opens with a short plain-language summary for learners, then gives the practical details users need — commands, configuration, error behavior, and honest limitations. Neither audience’s needs may be sacrificed to the other’s: warmth and storytelling never replace a command, a range, or a caveat, and reference density never buries the story.
- npm integration follows the recorded Q12 decision: root workspaces (`package.json:7-10`, `AGENTS.md:67-72`), packages named `@apollo/<name>`, versioned `0.1.0`, MIT licensed. Workspace scripts are run as `npm run build -w @apollo/<name>` / `npm test -w @apollo/<name>`.
- Node.js 20+ and npm (`README.md:59`); all packages currently `0.1.0` (`README.md:153-154`, `CHANGELOG.md:58`).
- No CI workflow may be created without owner approval (`AGENTS.md:76-77`); deployment automation is therefore a gated optional task, not a default deliverable.
- Do not silently decide open decisions Q1–Q15 (`AGENTS.md:96-104`). Site copy must label pinned-but-unconfirmed behavior as pending owner confirmation exactly as `docs/sun-language.md:145-152` does.
- No physical bulb or hardware may be required by any automated check (`AGENTS.md:83-84`); docs examples use the debug driver or finite examples only.
- A Sun program with an unknown colour/device or out-of-range literal must fail in the shared checker before any device is contacted (`AGENTS.md:86-87`) — docs examples must not present invalid-range programs as valid.

## Source Map (content ownership)

| Content | Canonical source (unchanged by this plan) | Site treatment |
|---|---|---|
| Sun language spec | `docs/sun-language.md` | Served verbatim via the `spec` docs instance at `/spec/sun-language` |
| Architecture/layers, testing rules, ask-before-changing | `AGENTS.md` | Summarized on the Architecture page with a link to the repo file; `AGENTS.md` stays normative |
| Overview, build/run commands, prerequisites, API table | `README.md` | Summarized on Intro/API pages; tables copied only with a source link and drift check (Task 3) |
| HTTP contract (paths, defaults, `400`/`404`/`502`, `lighta`) | `README.md:133-149`, overhaul plan Contracts | API page mirrors it and links the README section |
| Driver contract | `lib/drivers/README.md` | Drivers page summarizes + links; no restated contract |
| LSP/editor usage | `apps/lsp/README.md`, `editors/{vscode,nvim}/README.md`, `README.md:103-114` | Editors/LSP page links these files |
| Sun examples | `apps/interpreter/examples/{finite,wake-up,groups}.sun` | Examples page links repo files; at most a short excerpt of `finite.sun` with a sync check |
| Quickstart commands (build/test/run/server/dashboard) | `README.md:52-129`, `Makefile`, `AGENTS.md:53-63` | Quickstart page runs them verbatim (debug-driver-first); README remains the command reference |
| Feature inventory (“what’s in the repo”) | `README.md:11-28`, `AGENTS.md:22-39` | Welcome page tour summarizes each component with a link to its section/file; no feature is claimed beyond these lists |
| Limitations & release state | `README.md:14` (legacy port 9999 only), `CHANGELOG.md:65-85` (no tag yet, pending decisions) | Limitations callouts on Welcome/Architecture/Decisions pages; portfolio tone never upgrades these to promises |
| Overhaul plan + Q1–Q15 | `docs/superpowers/plans/2026-12-18-apollo-overhaul.md` | **Not** published as site docs (excluded from the spec instance); Decisions page summarizes status and links the plan file |

## Audiences & Narrative

The site tells one story from first page to last: **lights today are locked inside vendor apps and protocols; Apollo answers with one small, standard way to describe a light — a driver contract — and then opens that contract to every kind of front door.** Each page advances that story while standing alone for a reader who arrives mid-way from search or a navbar link. Specific wording, jokes, and section micro-copy are the implementer’s editorial choice; the structure, sequence, and content contracts below are not.

**Two reading paths through the same pages:**

- **Learners** (portfolio visitors, curious engineers): Welcome → Sun in practice → Architecture → Decisions. They get the idea, see a complete scene script, understand why the layers exist, and read the honest open-problems page last.
- **Users** (people building/running Apollo): Quickstart → Sun in practice → APIs → Editors/LSP → Sun spec instance. They get working commands first, then reference depth on demand.

**Progressive disclosure on every page:** (1) a two-to-four-sentence plain-language opening that says why this page exists in the story; (2) the practical payload — commands, tables, code — kept exact and complete; (3) a short “go deeper” footer linking the canonical file/instance route that owns the detail. A learner can stop after (1) plus the examples; a user can skim (1) and live in (2) without hunting.

**Feature coverage (thorough, in story order):** the Welcome page tours every component in `README.md:11-28` — C core and registry, Kasa and debug drivers, OCaml API, Go HTTP server, TypeScript client, dashboard, Sun interpreter + shared checker, `sun-lsp`, and VS Code/Nvim support — each with one honest sentence on what it does and a link onward. Nothing is presented as finished beyond what those sources claim: Kasa support is legacy port-9999 behavior (`README.md:14`), no release is tagged yet (`CHANGELOG.md:65-67`), and Q1–Q15 stay visibly open on the Decisions page.

**Landing page:** three plain entry links mirroring the paths — “Start using Apollo” (Quickstart), “See a Sun scene” (Sun in practice + spec link), “How it fits together” (Architecture) — presented as the numbered hairline index list (never cards, never badges), plus a one-paragraph project summary sourced from `README.md:3-9`. Editorial choices (hero copy, link wording) are the implementer’s; the three destinations and their order are contractual.

## Branding & Theming

The site’s identity is **“paper & ink, but it knows it’s paper & ink”** — a beautifully printed manual that doesn’t take itself seriously: warm paper, near-black ink, serif display headings, and amber used sparingly like a printer’s accent. It deliberately extends the dashboard’s existing semantics (`apps/dashboard/src/index.css`: system-ui body text, `#b91c1c` danger / `#065f46` success, the amber-700 accent from the original dashboard brand) while replacing its gray ground with paper. Direction chosen by owner from visual mockups (`/tmp/opencode/apollo-themes.html`, `/tmp/opencode/apollo-themes-round2.html`, `/tmp/opencode/apollo-themes-mixes.html`): the base is “Calm Manual” (serif headlines, hairline rails, file-tab code frames, one quiet amber), warmed with Sunroom Notebook’s cream paper and friendly voice; rejected alternatives were Warm Slate, Midnight Observatory, Swiss Signal, and the unmixed Sunroom Notebook. **Anti-pattern rule (owner-directed):** no badges or stickers (including “✦ now with…” pills), no marker/highlighter fills behind headline words, no tinted advertising-style blocks, and no generic three-card feature rows anywhere on the site — features are presented as a numbered hairline index list or flowing prose (see Shape & layout). All values below are contractual tokens, set by overriding Infima variables in `apps/docs/src/css/custom.css` (imported via `theme.customCss`); implementers may add tokens but must not silently change these values.

**Palette (light mode):**

| Token | Value | Source/role |
|---|---|---|
| `--ifm-color-primary` | `#b45309` (amber-700) | The one accent — active nav, links, rules, logo stroke; used sparingly, never as a fill |
| `--ifm-color-primary-dark` / `-darker` / `-darkest` | `#92400e` / `#78350f` / `#451a03` | Hover/pressed scale |
| `--ifm-color-primary-light` / `-lighter` / `-lightest` | `#d97706` / `#f59e0b` / `#fbbf24` | Dark-mode accent carry-over only (see below) |
| `--ifm-background-color` / `--ifm-background-surface-color` | `#fdfcf9` / `#fdfcf9` | Warm paper ground; cards stay transparent on paper |
| `--ifm-font-color-base` / `--ifm-font-color-secondary` | `#1c1917` / `#57534e` | Stone ink / warm muted text |
| `--ifm-color-success` / `--ifm-color-danger` | `#065f46` / `#b91c1c` | Lifted verbatim from the dashboard’s message/error colors |
| Hairlines (borders, rules) | `#e7e5e4` | Navbar bottom border, card dividers, code-block border |
| Navbar / footer | Paper navbar with hairline bottom border, ink brand text, amber active link / ink `#1c1917` footer block with paper text (the colophon) | No dark chrome bar in light mode |

**Palette (dark mode, `[data-theme='dark']`):** the paper inverts to warm charcoal — background `#1c1917`, surface `#292524`, base text `#e7e5e4`, secondary `#a8a29e`, hairlines `#44403c`; primary `#f59e0b`, dark `#d97706`, darker `#b45309`, darkest `#92400e`, light `#fbbf24`, lighter `#fcd34d`, lightest `#fde68a`. Navbar becomes the ink block (`#1c1917` with hairline border) and the footer stays ink — in dark mode the whole site sits on the colophon.

**Typography:** no webfont downloads. Display headings use a serif system stack (`Georgia, 'Times New Roman', serif`) at weight 700 — the printed-manual signal — but always in sentence case, never shouty title case. Body text uses the dashboard’s clean system sans (`-apple-system, 'Segoe UI', system-ui, sans-serif`) so long reference reading stays effortless. Code (including all Sun snippets) uses `ui-monospace, 'SF Mono', Menlo, Consolas, monospace` on a cream ground (`#faf6ef` light / `#292524` dark) with a hairline border — index-card, not terminal. Prism syntax theme otherwise remains the preset default.

**Shape & layout:** calm and ruled, structure from hairline rails rather than boxes; buttons are fully rounded pills (999px) — the only fully-round elements — and features are never presented as card grids: the landing page and Welcome tour use a numbered hairline index list (`01` Sun scenes / `02` One driver contract / `03` Editor-native — mono amber numerals, serif titles, one or two plain sentences each, hairline between rows), callouts are plain text with a 4px amber left rule on paper (no filled tint blocks, no badges, no highlighted headline words), and `--ifm-global-radius: 8px` applies to code frames and callouts. Content width and sidebar behavior stay Docusaurus defaults, with the boxed-sidebar treatment from the Calm Manual reference (tinted group surface, white pill active item).

**Logo & favicon:** a thin-line sun outline (amber-700 stroke, transparent fill) with one deliberately longer ray and a small amber center dot — geometric, but slightly imperfect on purpose so it reads hand-drawn rather than corporate. SVG at `apps/docs/static/img/logo.svg`, `logo-dark.svg` variant (amber-400 stroke) for dark mode; same mark as `favicon.svg`. No gradients, glows, or photographic imagery anywhere on the site; diagrams are simple inline SVG/mermaid in brand tokens.

**Landing hero:** plain paper, no gradient block, no badge or sticker, no highlighted words. Centered serif headline in ink (two lines maximum), warm-gray serif subtitle, primary button ink-filled pill with paper text, secondary button hairline-outline pill. Below it, the numbered hairline index list from Shape & layout — no card row.

**Color mode:** `colorMode: { defaultMode: 'light', respectPrefersColorScheme: true, disableSwitch: false }` — follows the reader’s system on first visit, toggle always available in the navbar.

**Personality & voice (binding):** paper & ink, but it does not take itself seriously. Copy is friendly and a little playful: contractions and plain words over formal phrasing, sentence-case headings, gentle bulb/sunshine jokes where they land naturally, and honest cheerfulness about unfinished bits (“the temperature range is still an open question — we’d rather tell you than invent one”). No corporate speak (no “leverage”, “synergy”, “robust ecosystem”), no marketing superlatives, and no hiding caveats behind charm: every joke still sits next to the exact command, range, or warning it introduces (Audiences & Narrative rules still govern). Error and limitation callouts are written like a helpful human, not a manual: (“That bulb isn’t answering — check the driver name and try the debug driver first.”) Implementers choose the actual jokes and phrasing; the register — warm, plain-spoken, slightly cheeky, never stuffy — is contractual.

## Review Focus

- The Sun spec page must be byte-for-byte the canonical file’s content: no MDX edits, no rewording, no stale copy — pinned by the Task 2 build-output check.
- Adding the workspace must not break the existing dashboard library build chain (`predev`/`prebuild` in `apps/dashboard/package.json:9-11`) — pinned by re-running root `npm test` and the dashboard build in Task 4.
- A broken internal link (authored page → spec instance route, or spec → repo file) must fail the build, not ship silently — `onBrokenLinks: 'throw'` pinned in Task 2.
- No page may present an open decision (Q1 temperature range, Q2 rounding confirmation, Q8 group abort, Q11 `--check`) as settled — pinned by the Task 3 wording check.
- The docs build output/cache must not pollute `git status` or collide with the C build directory — pinned by the Task 1 ignore check.
- Welcoming narrative must not obscure practical reality: a user following the Quickstart must encounter the debug-driver-first path, exact commands, exit codes, and the manual-only infinite-loop warning without digging — pinned by the Task 3 built-output greps for those strings.
- No generic product-pattern creep: no badges/stickers, marker-highlighted headline words, tinted advertising blocks, or three-card feature rows may appear in authored pages or the landing page — pinned in Task 3 by grepping the page sources for those patterns.

## Risks & Mitigations

- **Portfolio gloss obscuring reality:** a pleasant story can accidentally upgrade legacy-only Kasa support, untagged-release status, or pinned-but-unconfirmed decisions into promises. Mitigation: limitations callouts sourced from `README.md`/`CHANGELOG.md` (Source Map), open decisions always labeled open, and Task 3’s wording checks — enthusiasm is welcome, overclaiming is a build-review failure.
- **Documentation drift (highest risk):** presentation pages paraphrasing `README.md`/`AGENTS.md` will diverge. Mitigation: canonical-source table above; link-don’t-copy default; the two factual tables the site does reproduce (HTTP endpoints, validation ranges) carry source links and a grep-based drift check in Task 3.
- **MDX parsing of the canonical spec:** Docusaurus processes Markdown through MDX; a spec containing braces/JSX-like prose could break or render wrongly. Evidence: `docs/sun-language.md` currently contains no `{`/`}`/`<` hazards (grep-verified while planning), so the risk is low but real. Mitigation: Task 2’s build is the gate; if the spec fails to parse, stop and escalate the fallback choice (minimal meaning-preserving prose edits to the spec vs. alternate loading) — do not silently fork the spec into `apps/docs`.
- **React peer-dependency conflict in the workspace:** the dashboard pins React 19 (`apps/dashboard/package.json:17-18`); the scaffolded Docusaurus version’s React peer range must be compatible or npm hoisting will fight. Mitigation: Task 1 verifies resolution with a real `npm install`; if it cannot resolve cleanly, fall back (recorded decision) to giving `apps/docs` its own lockfile outside the root workspaces and documenting that exception in `AGENTS.md` — never force with `--legacy-peer-deps` silently.
- **Workspace/build-command breakage:** root `package.json` `test`/`build` scripts delegate to `@apollo/typescript`/`@apollo/dashboard` (`package.json:11-14`), and `make test` runs `npm test -w @apollo/typescript` (`Makefile:17`). Mitigation: additive-only workspace change; Task 4 re-runs root `npm test` and the dashboard build; docs build is **not** added to `make test` (keeps the hardware/toolchain test path unchanged and fast).
- **Build-output collision:** root `.gitignore:1` ignores `build/` (the C build dir) and line 6 ignores `dist/`; Docusaurus emits `build/` inside `apps/docs` plus a `.docusaurus/` cache. Mitigation: Task 1 adds `apps/docs/.gitignore` for `.docusaurus/` and confirms `git status` stays clean after a docs build; `make clean` semantics for the C `build/` are untouched.
- **Publishing the overhaul plan by accident:** pointing a docs instance at repo-root `docs/` would ingest `docs/superpowers/plans/…`. Mitigation: the `spec` instance uses `include: ['sun-language.md']` only (Task 2), and the generated route list is checked in Task 2’s verification.
- **Premature versioning/deployment:** no release is tagged yet (`CHANGELOG.md:65-67`) and CI needs owner approval. Mitigation: single unversioned docs tree, no `versioned_docs/`, no pages workflow except gated Task 5.

---

### Task 1: Scaffold `@apollo/docs` workspace package

**Files:**
- Create: `apps/docs/package.json`
- Create: `apps/docs/docusaurus.config.ts` (minimal valid config; completed in Task 2)
- Modify: `package.json` (add `"apps/docs"` to `workspaces`)
- Create: `apps/docs/.gitignore`
- Create: `apps/docs/docs/intro.md` (placeholder page so the site builds)
- Create: `apps/docs/sidebars.js`, `apps/docs/src/pages/index.tsx` (minimal home; replaced by real content in Task 3)
- Create: `apps/docs/src/css/custom.css` (Branding & Theming tokens, verbatim)
- Create: `apps/docs/static/img/logo.svg`, `apps/docs/static/img/logo-dark.svg`, `apps/docs/static/img/favicon.svg` (sun mark per Branding & Theming)

**Interfaces:**
- Consumes: root workspace conventions (`package.json`, `apps/dashboard/package.json`).
- Produces: workspace package `@apollo/docs` v`0.1.0`, MIT, with scripts `start`, `build`, `serve` (Docusaurus CLI defaults); later tasks rely on `npm run build -w @apollo/docs` succeeding.

- [ ] **Step 1: Write the failing check**

```bash
test -f apps/docs/package.json && npm run build -w @apollo/docs >/dev/null 2>&1 && echo OK || echo MISSING_OR_FAILING
```

Expected today: `MISSING_OR_FAILING`.

- [ ] **Step 2: Run it to verify failure**

Run the command above. Expected: `MISSING_OR_FAILING`.

- [ ] **Step 3: Scaffold minimally**

- `apps/docs/package.json`: name `@apollo/docs`, `version: 0.1.0`, `license: MIT`, `private: true`, dependencies `@docusaurus/core` + `@docusaurus/preset-classic` (versions pinned by the install in the next step — record resolved versions in the commit), scripts `start`/`build`/`serve`/`clear`.
- Add `"apps/docs"` to root `workspaces` (append; do not reorder existing entries).
- Minimal `docusaurus.config.ts`: `title: 'Apollo'`, `url`/`baseUrl` per Open Decision D2 below (placeholder `https://williammgalvin.github.io` / `/apollo/`), `onBrokenLinks: 'throw'`, classic preset with `docs` instance (`routeBasePath: 'docs'`, `sidebarPath: './sidebars.js'`), `blog: false`, `theme.customCss: ['./src/css/custom.css']`, navbar `logo` pointing at the sun mark (with dark-mode variant), `footer.style: 'dark'`, and `colorMode` per Branding & Theming.
- `src/css/custom.css`: the Branding & Theming Infima token tables implemented verbatim for `:root` and `[data-theme='dark']`, global radius, heading weight/tracking, and slate code-block ground. No webfonts.
- `apps/docs/.gitignore`: `.docusaurus/` and `build/` (belt-and-braces alongside root ignores).
- Placeholder `docs/intro.md` (“Apollo documentation — content lands in follow-up tasks”) and a minimal home page so the build is green before content work.
- Run `npm install` at the repo root. **Peer-dependency checkpoint:** if install fails or warns on React peers (dashboard pins React 19), stop and apply the recorded fallback from Risks (own lockfile, exclude from root workspaces, note in `AGENTS.md`) instead of forcing resolution. Record which path was taken in the commit body.

- [ ] **Step 4: Run verification**

```bash
npm run build -w @apollo/docs && test -d apps/docs/build && git status --short apps/docs | grep -v "^?? apps/docs/package.json" || true
git check-ignore apps/docs/build apps/docs/.docusaurus && echo IGNORED_OK
```

Expected: build succeeds; `apps/docs/build` and `.docusaurus/` are git-ignored; `git status` shows only the new source files, no build output. Also confirm the existing baseline still passes: `npm test` (root, TypeScript suite) green. Brand-token check: `grep -q "#b45309" apps/docs/src/css/custom.css && grep -q "#fdfcf9" apps/docs/src/css/custom.css && grep -q "#1c1917" apps/docs/src/css/custom.css && echo TOKENS_OK`.

- [ ] **Step 5: Commit**

```bash
git add package.json package-lock.json apps/docs/package.json apps/docs/docusaurus.config.ts apps/docs/sidebars.js apps/docs/.gitignore apps/docs/docs/intro.md apps/docs/src/pages/index.tsx apps/docs/src/css/custom.css apps/docs/static/img/
git commit -m "feat(docs): scaffold @apollo/docs Docusaurus workspace"
```

### Task 2: Serve the canonical Sun spec via a second docs instance

**Files:**
- Modify: `apps/docs/docusaurus.config.ts` (add `spec` plugin instance)
- Create: `apps/docs/sidebarsSpec.js`
- Modify: navbar items (add “Sun spec” link to `/spec/sun-language`)

**Interfaces:**
- Consumes: `docs/sun-language.md` at repo root (unmodified); preset-classic default instance from Task 1.
- Produces: route `/spec/sun-language` rendering the canonical file verbatim; instance id `spec` with `path: '../../docs'`, `routeBasePath: 'spec'`, `include: ['sun-language.md']`, `sidebarPath: './sidebarsSpec.js'`, `editUrl` as a function returning the GitHub blob URL for `docs/sun-language.md` under `WilliammGalvin/apollo` (repo moved; use the current remote owner casing).

- [ ] **Step 1: Write the failing check**

```bash
npm run build -w @apollo/docs >/dev/null 2>&1 && grep -q "@device" apps/docs/build/spec/sun-language/index.html && echo SPEC_OK || echo SPEC_MISSING
```

Expected today: `SPEC_MISSING` (no spec instance yet).

- [ ] **Step 2: Run it to verify failure**

Expected: `SPEC_MISSING`.

- [ ] **Step 3: Implement the spec instance**

In `docusaurus.config.ts` `plugins`, add:

```ts
['@docusaurus/plugin-content-docs', {
  id: 'spec',
  path: '../../docs',
  routeBasePath: 'spec',
  include: ['sun-language.md'],
  sidebarPath: './sidebarsSpec.js',
  editUrl: ({docPath}: {docPath: string}) =>
    `https://github.com/WilliammGalvin/apollo/blob/main/docs/${docPath}`,
}]
```

- `sidebarsSpec.js`: single manual item `sun-language` suffices initially.
- Navbar: add `{ to: '/spec/sun-language', label: 'Sun spec', position: 'left' }`.
- **Do not edit `docs/sun-language.md`.** If the build fails on MDX parsing of the spec, stop and surface the fallback decision (Risks) rather than forking content.

- [ ] **Step 4: Run verification**

```bash
npm run build -w @apollo/docs && grep -q "@device" apps/docs/build/spec/sun-language/index.html && grep -q "Validation ranges" apps/docs/build/spec/sun-language/index.html && echo SPEC_OK
find apps/docs/build/spec -name "*.html" | sort   # expect only sun-language; no superpowers/plan pages
```

Expected: `SPEC_OK`; exactly one spec route; no overhaul-plan page generated.

- [ ] **Step 5: Commit**

```bash
git add apps/docs/docusaurus.config.ts apps/docs/sidebarsSpec.js
git commit -m "feat(docs): serve canonical Sun spec via spec docs instance"
```

### Task 3: Authored presentation pages (welcome, quickstart, Sun in practice, architecture, APIs, editors, decisions)

**Files:**
- Create: `apps/docs/docs/intro.md`
- Create: `apps/docs/docs/quickstart.md`
- Create: `apps/docs/docs/sun-examples.md`
- Create: `apps/docs/docs/architecture.md`
- Create: `apps/docs/docs/apis.md`
- Create: `apps/docs/docs/editors.md`
- Create: `apps/docs/docs/decisions.md`
- Modify: `apps/docs/sidebars.js` (manual sidebar in narrative order: intro, quickstart, sun-examples, architecture, apis, editors, decisions)
- Modify: `apps/docs/src/pages/index.tsx` (landing hero per Branding & Theming — plain paper, centered serif headline with no badge/highlight, ink pill primary button + hairline-outline secondary — plus the three entry links from Audiences & Narrative as the numbered hairline index list, never a card row)

**Interfaces:**
- Consumes: canonical sources per the Source Map; `/spec/sun-language` route from Task 2.
- Produces: the public documentation surface — one coherent story serving both audiences (see Audiences & Narrative). Every page follows the three-beat structure there: plain-language opening, exact practical payload, canonical “go deeper” links. Wording and voice are the implementer’s editorial choice; the contracts below are not. Content contracts:
  - `intro` (Welcome): the story opening — what Apollo is and why (purpose from `README.md:3-9`), the feature tour over every component in `README.md:11-28` (one honest sentence + onward link each), and the two reading paths named explicitly so each audience sees its route. Includes a Limitations callout (legacy port-9999 Kasa only, no tagged release yet) sourced from `README.md:14` and `CHANGELOG.md:65-67`. No new capability claims.
  - `quickstart`: the user’s first twenty minutes, commands verbatim from `README.md`/`Makefile`/`AGENTS.md:53-63` — prerequisites, `npm install` at root, `make build`, `make test`, `make run` (finite debug example), `sun <file.sun>` with exit-code meanings (usage 2, checker/parse 1), `make server` with `APOLLO_SERVER_DRIVER=debug` for hardware-free runs, dashboard `npm run dev -w @apollo/dashboard` and `VITE_APOLLO_API_URL`. Debug-driver-first ordering is contractual: no step requires a physical bulb.
  - `sun-examples` (Sun in practice): a friendly walkthrough anchored on `apps/interpreter/examples/finite.sun` (full file linked on GitHub; short annotated excerpts only), then `groups.sun` (flat groups) and `wake-up.sun` (waits/loops as a routine). Teaches `@device`/`@color`/`@group`, `start:`, target-first commands, durations, and finite loops by example, with the infinite-loop sample clearly marked manual-only, never in automated tests (mirrors `CHANGELOG.md:24-26` and `AGENTS.md:85`). Every normative claim links `/spec/sun-language`; this page teaches, the spec instance governs.
  - `architecture`: the layer table from `AGENTS.md:12-20` explained as the story’s backbone — drivers → C interface → OCaml/TypeScript APIs → apps — walking one command’s journey (dashboard click / Sun line → API → C core → driver → bulb or debug print), with the driver contract summarized and linked to `lib/drivers/README.md`, and ownership rules linked to `AGENTS.md`. Includes the testing-without-hardware story (debug driver + near-zero waits, `AGENTS.md:83-92`) as a feature, not a footnote.
  - `apis`: endpoint table mirroring `README.md:138-142` (paths, params, ranges, `200`/`400`/`404`/`502`, default `lighta`, `APOLLO_SERVER_DRIVER=debug`) with a “Source: README API section” link; TypeScript client usage from the real surface (`createApolloClient({baseUrl})`, `ApolloClient.on/off/setBrightness/setHsv/setColorTemp`, `ApolloError` from `lib/typescript/src/types.ts`/`client.ts`); dashboard configuration (`VITE_APOLLO_API_URL`, Q13) from `README.md:128-129`; temperature range shown as **Q1 open**, never as a fixed range.
  - `editors`: `sun-lsp` feature tour (diagnostics from the shared `Sun_check`, hover, completion, definition, document symbols — `README.md:103-114`) with setup summarized and deep-linked to `apps/lsp/README.md`, `editors/vscode/README.md`, and `editors/nvim/README.md`; the “same checker as the interpreter” point is the story beat, linked to the spec instance’s semantics section.
  - `decisions`: the honest engineering page — Q1–Q15 status framed as “what’s decided, what’s pinned, what’s still open,” with implemented pins labeled “pinned in implementation, pending owner confirmation” for Q2/Q6/Q8/Q11 exactly as `docs/sun-language.md:145-152` words them; post-v1 candidates (named scenes, fades, `--check`) named as future work from `AGENTS.md:43-45`; link to the overhaul plan file on GitHub. No decision is presented as settled beyond what `AGENTS.md` records.

- [ ] **Step 1: Write the failing checks**

```bash
for p in intro quickstart sun-examples architecture apis editors decisions; do test -f "apps/docs/docs/$p.md" || echo "MISSING $p"; done
grep -rn "2700K\|1000K\|12000K" apps/docs/docs/ && echo INVENTED_TEMP_RANGE || echo TEMP_RANGE_OK
```

Expected today: all pages `MISSING`.

- [ ] **Step 2: Run to verify failure**

Expected: seven `MISSING` lines.

- [ ] **Step 3: Author the seven pages and the landing page**

Follow the per-page contracts in Interfaces and the three-beat page structure in Audiences & Narrative (plain-language opening → exact practical payload → canonical “go deeper” links). Voice, headlines, jokes, and micro-copy are the implementer’s editorial choice within the binding register in Branding & Theming (friendly, plain-spoken, slightly cheeky, never stuffy — the site takes its subject seriously and itself lightly); page order, required commands/facts, limitations callouts, and every source link are contractual. Use Docusaurus internal links (`/spec/sun-language`) for in-site references and absolute GitHub blob URLs (`https://github.com/WilliammGalvin/apollo/blob/main/<path>`) for repo files. Keep each page a summary: if a paragraph is normative in a canonical file, link instead of copying. Build the landing page last, from the finished pages: hero summary sourced from `README.md:3-9` plus the three entry links as a numbered hairline list (Quickstart, Sun in practice, Architecture) in that order — no badges, highlighted headline words, tinted blocks, or card rows anywhere (Branding & Theming anti-pattern rule).

- [ ] **Step 4: Run verification**

```bash
npm run build -w @apollo/docs && echo BUILD_OK
grep -q "Q1" apps/docs/build/docs/decisions/index.html && echo DECISIONS_OK
grep -q "APOLLO_SERVER_DRIVER=debug" apps/docs/build/docs/quickstart/index.html && grep -q "make run" apps/docs/build/docs/quickstart/index.html && echo QUICKSTART_OK
grep -q "sun-lsp" apps/docs/build/docs/editors/index.html && echo EDITORS_OK
grep -rn "safe to merge\|guaranteed" apps/docs/docs/ || echo WORDING_OK
```

Expected: build passes with `onBrokenLinks: 'throw'` (proves every internal link resolves, including to the spec instance); decisions page renders Q1–Q15 statuses; the Quickstart’s hardware-free path and exact commands survived the narrative rewrite into the built HTML (the welcoming-tone safeguard from Review Focus).

- [ ] **Step 5: Commit**

```bash
git add apps/docs/docs apps/docs/sidebars.js apps/docs/src/pages/index.tsx
git commit -m "feat(docs): add welcome, quickstart, Sun, architecture, API, editors, and decisions pages"
```

### Task 4: Integration — root docs, Makefile, workspace regression check

**Files:**
- Modify: `README.md` (add a short “Documentation site” subsection under Frontend or Notes: workspace name, `npm install` once, `npm run start -w @apollo/docs`, `npm run build -w @apollo/docs`, canonical-source rule)
- Modify: `AGENTS.md` (directory map entry for `apps/docs`; recorded-decision bullet for site placement/content sourcing once taken)
- Modify: `CHANGELOG.md` (`Unreleased → Added`: Docusaurus site)
- Modify: `Makefile` (**optional, recorded choice:** add a `docs` target mirroring `server` style; do **not** add the docs build to `make test` — see Risks)

**Interfaces:**
- Consumes: Tasks 1–3 outputs; existing root scripts (`package.json:11-14`) and `make test` (`Makefile:14-17`) unchanged in behavior.
- Produces: documented, discoverable docs workflow that cannot silently break the TS/dashboard builds.

- [ ] **Step 1: Write the failing check**

```bash
grep -q "@apollo/docs" README.md AGENTS.md && grep -q "Docusaurus" CHANGELOG.md && echo DOCS_WIRED || echo NOT_WIRED
```

Expected today: `NOT_WIRED`.

- [ ] **Step 2: Run to verify failure**

Expected: `NOT_WIRED`.

- [ ] **Step 3: Implement integration**

- README: one subsection, commands exactly as in Interfaces; state that `docs/sun-language.md` remains canonical and is served at `/spec/sun-language`.
- AGENTS.md: directory-map bullet for `apps/docs`; Recorded-decisions bullet capturing placement (D1), content sourcing (spec instance), and the React-peer outcome from Task 1.
- CHANGELOG: `Unreleased → Added` entry.
- Makefile (if the optional target is taken): `docs:` running `npm run build -w @apollo/docs`. Leave `make test` untouched.

- [ ] **Step 4: Run the regression verification (existing conventions)**

```bash
npm test                                    # existing root convention → @apollo/typescript suite (baseline: 11 passed)
npm run build -w @apollo/dashboard          # existing workspace build convention
npm run build -w @apollo/docs               # new site build
git status --short                          # expect only intended source edits; no build/ or .docusaurus noise
```

Expected: all three green; tree clean of generated output. (Full `make test` remains the final gate before any release, unchanged by this plan.)

- [ ] **Step 5: Commit**

```bash
git add README.md AGENTS.md CHANGELOG.md Makefile
git commit -m "docs: wire Docusaurus site into README, AGENTS.md, and changelog"
```

### Task 5 (GATED — owner approval required): GitHub Pages deployment

**Files (only if approved):**
- Create: `.github/workflows/pages.yml`
- Modify: `apps/docs/docusaurus.config.ts` (final `url`/`baseUrl`/`organizationName`/`projectName`/`trailingSlash` per D2)

**Interfaces:**
- Consumes: built site from Task 4; owner approval for CI (per `AGENTS.md:76-77`, CI is only added with owner approval).
- Produces: deployed site at the project Pages URL; local builds remain the default workflow until this runs.

- [ ] **Step 1:** Confirm owner approval for a CI workflow and for the Pages target (D2). Without it, stop — this task does not start.
- [ ] **Step 2:** Add the workflow using `actions/configure-pages`/`actions/upload-pages-artifact`/`actions/deploy-pages` conventions for Docusaurus `build/` output from `apps/docs` (run `npm ci` + `npm run build -w @apollo/docs` in the job; no other workspace build required).
- [ ] **Step 3:** Verify locally first with Task 4’s commands, then push and confirm the workflow run and the live `/spec/sun-language` route.
- [ ] **Step 4:** Commit workflow + final config together.

---

## Open Decisions (assumptions recorded, not silently decided)

- **D1 Site placement:** assumed `apps/docs` as workspace `@apollo/docs` (fits the recorded Q12 workspace pattern). Alternative: top-level `website/` (Docusaurus convention) outside the apps layer — choose in Task 1 if the layering objection matters more than convention.
- **D2 Deployment target & `baseUrl`:** assumed GitHub Pages project site (`url: https://williammgalvin.github.io`, `baseUrl: /apollo/`, `organizationName: WilliammGalvin`, `projectName: apollo`, `trailingSlash: false`). Note the remote owner casing changed to `WilliammGalvin` (push output); confirm final values before Task 5. No deployment exists until the gated task runs.
- **D3 Spec-route name:** assumed `/spec/sun-language` (instance `spec`). Alternative: serve at `/docs/sun-language` via a single-instance layout — rejected here because it would force authored pages into the canonical `docs/` tree or fork the spec.
- **D4 Authored-page home:** assumed `apps/docs/docs` (presentation) with repo `docs/` reserved for canonical specs (`sun-language.md` only today). Alternative: author pages directly in repo `docs/` beside the spec.
- **D5 Versioning:** assumed none — single current docs tree, no `versioned_docs`, until a `v0.1.0` tag exists (`CHANGELOG.md:65-67` shows no tag cut yet).
- **D6 React peer resolution:** outcome depends on the Docusaurus version resolved at scaffold against the dashboard’s React 19; the fallback (separate lockfile, outside root workspaces) is pre-recorded in Risks/Task 1 and must be documented in `AGENTS.md` if taken.
- **D7 Search/analytics/i18n:** none in v1 (no plugin, no tracking, English only) unless owners request otherwise.
- **D8 MDX fallback:** if the canonical spec fails MDX parsing at build time, the choice between minimal meaning-preserving prose edits to `docs/sun-language.md` and an alternate loading mechanism is escalated, not decided in-task.
- **D9 Editorial voice:** specific wording, headlines, humor, imagery, and landing-page micro-copy are deliberately left to the implementer. The plan fixes only structure (page set and sidebar order), audience paths, required facts/commands, limitations callouts, and canonical links. If implementation review wants a house voice guide, that is a separate owner decision.

## Verification Plan

Existing project conventions used to verify this integration (baseline captured while planning: root `npm test` → **11 passed**):

1. `npm test` — root script delegating to `@apollo/typescript` (`package.json:12`); proves the workspace addition did not disturb the recorded Q12 build/test chain.
2. `npm run build -w @apollo/dashboard` — existing workspace build convention (`README.md:125`, `AGENTS.md:71`); proves dashboard `prebuild` library ordering still works.
3. `npm run build -w @apollo/docs` — the one new command this plan adds; with `onBrokenLinks: 'throw'` it doubles as the link-integrity and spec-instance check.
4. `make test` remains the unchanged full gate before any release (C + dune + Go + TypeScript client tests, `Makefile:14-17`); not modified by this plan.
