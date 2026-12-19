# Sun documentation highlighting — design

Date: 2026-12-19
Status: approved by owner (native Prism approach selected)

## Intent

Sun's syntax is now formalized in `docs/sun-language.md` (token table,
lexical and syntactic grammar, Q1–Q15 settled). The Docusaurus site
(`apps/docs`) already uses ```` ```sun ```` fences — in the canonical spec
served at `/spec/sun-language` and in `apps/docs/docs/sun-examples.md` —
but Prism has no built-in `sun` language, so those blocks render as plain
text. This change gives them real highlighting.

## Goals

- ```` ```sun ```` blocks highlight in both docs instances (authored pages
  and the verbatim spec instance) with the existing `github` (light) /
  `dracula` (dark) Prism themes from `docusaurus.config.ts`.
- The grammar mirrors the spec token table and the existing editor
  grammars (`editors/vscode/syntaxes/sun.tmLanguage.json`,
  `editors/nvim/syntax/sun.vim`), so all three stay consistent:
  `%` line comments; `@device`/`@color`/`@group` directives; `start` and
  `loop` control keywords; command keywords `on|off|brightness|hsv|temp|
  wait|log`; `rgb`; `inf`; double-quoted strings with backslash escapes;
  durations (`500ms`, `5s`, `1m`) distinct from integers; identifiers;
  punctuation `[ ] , = :`.
- Case-insensitive keywords (Q3) highlight the same as lowercase.
  Identifiers that start with a digit/`_`/`.` are an edge case the editor
  grammars also approximate; keep parity with them rather than inventing
  new rules here.

## Non-goals

- Changing the examples, the spec, or any fence labels.
- Touching the VS Code / Neovim editor grammars.
- Adding a dependency, or forking/swizzling the whole CodeBlock component.

## Constraints

- The spec instance is served verbatim from `docs/sun-language.md`; the
  fix must be site-level (Docusaurus/Prism configuration), not edits to
  the spec's fences.
- Docusaurus 3.10.2 / prism-react-renderer 2.3.0 already in
  `apps/docs/package.json`; no new packages.
- `make test` must stay unaffected (docs build is deliberately not part
  of it, per AGENTS.md).

## Approaches considered

1. **Native Prism grammar via swizzled `prism-include-languages.js`
   (chosen).** Docusaurus's supported mechanism for custom languages:
   swizzle `prism-include-languages` into `apps/docs/src/theme/`, require
   a local Prism language definition registering `Prism.languages.sun`.
   No `additionalLanguages` entry needed (that list only accepts
   Prism-provided components). Existing themes, line highlighting, and
   the copy button keep working; both docs instances share one theme
   config, so one registration covers the spec verbatim.
2. **Swizzle CodeBlock with hand-rolled tokenizing.** More control, but
   heavier, risks breaking Docusaurus code-block features, and creates a
   third grammar to maintain alongside the editor ones. Rejected.
3. **Relabel fences to a built-in language** (e.g. `python`). Zero code,
   but mis-highlights directives/durations and contradicts the formal
   token table. Rejected.

## How it gets built

- Create `apps/docs/src/theme/prism-include-languages.js` based on the
  upstream swizzled file for `@docusaurus/theme-classic` 3.10.2, plus a
  `require` of the local Sun Prism definition (registered inside the
  same file or a sibling `prism-sun.js` — builder's call).
- Define token types using standard Prism names (`comment`, `string`,
  `keyword`, `number`, `punctuation`, `builtin`, etc.) so the existing
  `github`/`dracula` themes color them without custom CSS.
- Verify: `npm run build -w @apollo/docs` succeeds; built HTML for
  `/spec/sun-language` and `/docs/sun-examples` contains Prism token
  spans (`token keyword`, `token string`, ...) inside the `sun` blocks;
  spot-check that a non-Sun block (e.g. `bash` in quickstart) still
  highlights.

## Left to the builder

- Exact file split (inline definition vs sibling module).
- Whether `start:`'s colon gets its own capture (editor grammars treat
  `start` as control keyword and `:` as punctuation); parity with the
  editor grammars is the tie-breaker.
