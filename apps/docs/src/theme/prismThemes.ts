import { themes, type PrismTheme } from 'prism-react-renderer';

/**
 * Prism themes fitted to the paper-and-ink canvases in custom.css.
 *
 * The preset light theme (github) was designed for white; on pale
 * code canvases several of its tokens fall below WCAG AA for normal
 * text (comment 2.49:1, number/variable 2.37:1, string 3.96:1).
 * apolloLight therefore uses deep solar inks — gold-brown keyword,
 * rust string, burnt-orange number, deep teal names — each measured
 * at >= 5.7:1 on the #fdf6da canvas (comment is the lowest at 5.77:1).
 * apolloDark keeps the dracula palette on #282a36 and only raises its
 * comment color (3.03:1 -> 5.65:1).
 */
export const apolloLightTheme: PrismTheme = {
  plain: {
    color: '#23231f',
    backgroundColor: '#fdf6da',
  },
  styles: [
    {
      types: ['comment', 'prolog', 'doctype', 'cdata'],
      style: { color: '#5f6252', fontStyle: 'italic' },
    },
    {
      types: ['string', 'char', 'regex'],
      style: { color: '#8a3324' },
    },
    {
      types: ['keyword', 'selector', 'tag', 'atrule'],
      style: { color: '#6e5500' },
    },
    {
      types: ['number', 'boolean'],
      style: { color: '#7c2d12' },
    },
    {
      types: ['builtin', 'constant', 'duration', 'variable', 'parameter'],
      style: { color: '#0f5f6e' },
    },
    {
      types: ['function'],
      style: { color: '#6d28a8' },
    },
    {
      types: ['punctuation', 'operator'],
      style: { color: '#44403c' },
    },
    {
      types: ['property'],
      style: { color: '#23231f' },
    },
  ],
};

export const apolloDarkTheme: PrismTheme = {
  ...themes.dracula,
  styles: themes.dracula.styles.map((entry) =>
    entry.types.includes('comment')
      ? { ...entry, style: { ...entry.style, color: '#a8a29e' } }
      : entry,
  ),
};
