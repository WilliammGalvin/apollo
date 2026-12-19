# Sun Documentation Highlighting Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make existing ```` ```sun ```` fences in the Docusaurus docs (authored pages and the verbatim Sun spec) render with real Prism syntax highlighting.

**Architecture:** Register a custom Prism grammar `sun` through Docusaurus's supported swizzle point, `src/theme/prism-include-languages.js`: copy the upstream `@docusaurus/theme-classic` 3.10.2 file verbatim, then require a sibling local definition `prism-sun.js` while the swizzled file has mounted the prism-react-renderer Prism instance on `globalThis.Prism`. Token names are standard Prism types so the existing `github`/`dracula` themes in `docusaurus.config.ts` color them with no config or CSS change. No new dependency, no fence or content edits.

**Tech Stack:** Docusaurus 3.10.2, prism-react-renderer 2.3.0, prismjs component conventions, Node 20+.

**Spec:** `docs/superpowers/specs/2026-12-19-sun-docs-highlighting-design.md`

## Global Constraints

- No new packages in `apps/docs/package.json`; Docusaurus 3.10.2 / prism-react-renderer `^2.3.0` as-is.
- Grammar mirrors `docs/sun-language.md` token table and the editor grammars (`editors/vscode/syntaxes/sun.tmLanguage.json`, `editors/nvim/syntax/sun.vim`); where they disagree with each other, follow the spec token table.
- Do not edit `docs/sun-language.md`, any ```` ```sun ```` fence, or the editor grammars; the fix is site-level only (the spec instance is served verbatim).
- Do not add `sun` to `themeConfig.prism.additionalLanguages` — that list only accepts Prism-provided components; custom registration in `prism-include-languages.js` is the supported mechanism (Docusaurus 3.10.2 code-blocks guide).
- Docs build stays out of `make test` (AGENTS.md); verification is `npm run build -w @apollo/docs` only.

## Review Focus

- Uppercase/mixed-case keywords (`START:`, `Brightness`) — Q3 makes keywords case-insensitive, so they must highlight like lowercase; a case-sensitive regex would silently miss them.
- `%` inside a string (e.g. `log "100% warm"`) — must stay string-colored, not comment-colored; comment must be ordered after string.
- `500ms`/`5s`/`1m` duration vs bare `500` integer, and `120min` (spec: a single IDENT, not a duration) — duration regex needs a word boundary that rejects trailing letters.
- Escaped quotes in strings (`"say \"hi\""`) — one string token, escape sequence not ending the string early.
- Non-Sun blocks (e.g. `bash` in quickstart) and the light/dark themes — the swizzled file must preserve upstream `additionalLanguages` loading and cleanup exactly, or every other block breaks.

---

### Task 1: Custom Prism `sun` grammar for the docs site

**Files:**
- Create: `apps/docs/src/theme/prism-sun.js` — Prism component-style definition registering `Prism.languages.sun`.
- Create: `apps/docs/src/theme/prism-include-languages.js` — swizzled copy of upstream `node_modules/@docusaurus/theme-classic/src/theme/prism-include-languages.ts` (JS form, same logic), plus one `require('./prism-sun')`.
- Test: scratch verification script under `/tmp/opencode/` (not committed) plus built-HTML inspection.

**Interfaces:**
- Consumes: upstream contract `prismIncludeLanguages(PrismObject)` — mounts `PrismObject` as `globalThis.Prism`, requires `prismjs/components/prism-<lang>` for each `additionalLanguages` entry, then deletes/restores `globalThis.Prism`. The new `require('./prism-sun')` must sit between the `additionalLanguages` loop and the cleanup, while `globalThis.Prism` is the mounted instance.
- Produces: `Prism.languages.sun`, picked up automatically for every ```` ```sun ```` fence in both docs instances. No config change in `docusaurus.config.ts`.

- [x] **Step 1: Verify the current failure**

Run: `npm run build -w @apollo/docs && grep -c 'token keyword' apps/docs/build/spec/sun-language/index.html || true`
Expected: build succeeds but the `sun` blocks contain no Prism token spans (`token keyword` absent from the example block), confirming `sun` is unhighlighted today.

- [x] **Step 2: Create `apps/docs/src/theme/prism-sun.js`**

Component-style definition: an IIFE taking `Prism` (`(function (Prism) { ... })(Prism);`, matching prismjs component conventions), assigning `Prism.languages.sun = { ... }` with key order chosen so earlier keys win at the same start position (Prism matches in object-insertion order):

1. `comment`: `/%.*/` (to end of line; no `$` anchor needed in Prism tokens) — placed after `string` so `%` inside a string is not a comment.
2. `string`: a double-quoted, single-line pattern that allows `\"`/`\\` escapes without ending the string: `/"(?:\\.|[^"\\\n])*"/`.
3. `directive`: `/@(?:device|color|group)\b/i` — renders via `keyword` aliasing is not automatic; use a token name the themes already style, or define the key as `keyword` with an alias. Simplest parity with existing themes: name the token `keyword` and let directives share keyword color (the VS Code grammar gives them their own scope, but Prism github/dracula have no directive scope; sharing `keyword` is the builder-settled call per the design's "left to builder").
4. `keyword` (control + commands): case-insensitive alternation of `start`, `loop`, `on`, `off`, `brightness`, `hsv`, `temp`, `wait`, `log`, `rgb` with `\b` boundaries (`/i` flag per Q3).
5. `constant` (for `inf`): `/\binf\b/i` mapping to a token the themes color as constant/builtin-style (e.g. `builtin`).
6. `number` durations before plain integers: `/\b\d+(?:ms|s|m)\b/` must be tried first and the trailing `\b` rejects `120min` (falls through to identifier/other); then plain integers `/\b\d+\b/`.
7. `punctuation`: `/[\[\],=:]/`.
8. Identifiers: leave un-tokenized (default text color) or tokenize with `/\b[A-Za-z_][\w.]*/` as `variable`-style only if a theme styles it distinctly; default to leaving identifiers plain, matching how github/dracula themes treat unknown text — this is the parity tie-breaker with the editor grammars' `variable.other` being visually plain in most themes.

- [x] **Step 3: Create `apps/docs/src/theme/prism-include-languages.js`**

Copy upstream logic from `node_modules/@docusaurus/theme-classic/src/theme/prism-include-languages.ts` (skip the TS types/imports; use `require('@generated/docusaurus.config')` equivalent — check what the built upstream `.js` in that package's `lib/theme/` uses and mirror it exactly, since swizzled files ship as plain JS in `src/theme`). Keep the `php` special case and the `globalThis.Prism` mount/cleanup verbatim. Insert `require('./prism-sun');` immediately after the `additionalLanguages.forEach(...)` loop and before cleanup. Add a comment noting this is a swizzled copy plus the Sun registration, so future Docusaurus upgrades know to re-diff against upstream.

- [x] **Step 4: Quick tokenization check (scratch, not committed)**

Write `/tmp/opencode/check-sun-prism.js`: load the same Prism instance Docusaurus uses (`prism-react-renderer`'s exported `Prism`), run the upstream include function and `./prism-sun` registration the way `prism-include-languages.js` does, tokenize the spec example (`docs/sun-language.md` lines 18–33) plus edge inputs `START:`, `log "100%"`, `120min`, `"say \"hi\""`, and assert: `start`/`Brightness` tokenize as keyword, `%` inside the string is part of the string token, `120min` is not a duration token, escaped quote stays inside one string token. Print token types; every assertion must pass before proceeding (this pins the Review Focus cases cheaply, without a browser).

- [x] **Step 5: Build the docs and verify in built HTML**

Run: `npm run build -w @apollo/docs`
Expected: build succeeds (no broken-link or Prism errors). Then:
- `grep -o 'token keyword' apps/docs/build/spec/sun-language/index.html | head` — present.
- Same check on `apps/docs/build/docs/sun-examples/index.html` — present (authored instance).
- `grep -c 'token' apps/docs/build/docs/quickstart/index.html` — non-zero (bash/other blocks still highlight; upstream swizzle preserved).

- [x] **Step 6: Visual spot-check**

Run `npm run serve -w @apollo/docs` (or `npx serve` on `apps/docs/build`) is optional; if a browser is unavailable, the Step 5 greps plus Step 4 token assertions are sufficient evidence. Do not record screenshots into the repo.

- [ ] **Step 7: Commit** — left uncommitted for owner review

```bash
git add apps/docs/src/theme/prism-sun.js apps/docs/src/theme/prism-include-languages.js docs/superpowers/specs/2026-12-19-sun-docs-highlighting-design.md docs/superpowers/plans/2026-12-19-sun-docs-highlighting.md
git commit -m "docs: highlight Sun code blocks with a custom Prism grammar"
```

---

## Self-review

- Spec coverage: goal (both instances) → Task 1 Steps 2–5; token/token-table parity → Step 2 ordering list; themes without CSS/config change → Step 3 + Global Constraints; editor grammars untouched → no task modifies them; no new dependency → Step 2/3 use only installed packages.
- Step scan: each step is one checkable action; the only code-level choices left open (directive token name, identifier tokenizing) are explicitly delegated by the design doc with a stated default, so they are decisions, not gaps.
- Review Focus items each map to a Step 4 assertion (`START:`, `%`-in-string, `120min`, escaped quote) and Step 5 (`bash` still highlighted, both instances).
- Proportion: one task, two small new files — appropriate for a small change.
