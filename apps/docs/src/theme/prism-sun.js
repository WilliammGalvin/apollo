/**
 * Prism grammar for Sun (Apollo's scene-runner language).
 *
 * Mirrors the token table in docs/sun-language.md and the editor grammars
 * (editors/vscode/syntaxes/sun.tmLanguage.json,
 * editors/nvim/syntax/sun.vim). Registered by the swizzled
 * prism-include-languages.js while globalThis.Prism is mounted.
 *
 * Token order matters: Prism tries keys in insertion order at a given
 * position, so strings come before comments (% inside a string stays a
 * string), durations before integers/identifiers (500ms is one token;
 * 120min is not a duration and falls through to identifier), and keywords
 * before identifiers (keywords are case-insensitive, Q3).
 */
(function (Prism) {
  Prism.languages.sun = {
    string: {
      pattern: /"(?:\\.|[^"\\\r\n])*"/,
      greedy: true,
    },
    comment: /%.*/,
    keyword: {
      // @device/@color/@group directives share keyword colouring (Prism
      // themes have no directive scope); start/loop are control keywords,
      // the rest are commands, rgb is the colour keyword.
      pattern:
        /@(?:device|color|group)\b|\b(?:start|loop|on|off|brightness|hsv|temp|wait|log|rgb)\b/i,
      greedy: true,
    },
    builtin: {
      pattern: /\binf\b/i,
      alias: 'constant',
    },
    number: [
      {
        // Durations: <integer>(ms|s|m). The trailing \b rejects 120min.
        pattern: /\b\d+(?:ms|s|m)\b/,
        alias: 'duration',
      },
      /\b\d+\b/,
    ],
    punctuation: /[\[\],=:]/,
    // Identifiers: word-char+ per the spec lexical grammar (letters,
    // digits, _, .). Placed last so keywords/numbers/durations win.
    variable: /[\w.]+/,
  };
})(Prism);
