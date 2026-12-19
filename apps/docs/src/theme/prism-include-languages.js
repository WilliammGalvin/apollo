/**
 * Swizzled copy of @docusaurus/theme-classic's prism-include-languages
 * (v3.10.2, lib/theme/prism-include-languages.js), plus one addition:
 * requiring ./prism-sun so ```sun fences highlight with a custom Prism
 * grammar. When upgrading Docusaurus, re-diff this file against the new
 * upstream copy and re-apply that single require.
 *
 * Copyright (c) Facebook, Inc. and its affiliates.
 *
 * This source code is licensed under the MIT license found in the
 * LICENSE file in the root directory of this source tree.
 */
import siteConfig from '@generated/docusaurus.config';

export default function prismIncludeLanguages(PrismObject) {
  const {
    themeConfig: {prism},
  } = siteConfig;
  const {additionalLanguages} = prism;
  // Prism components work on the Prism instance on the window, while prism-
  // react-renderer uses its own Prism instance. We temporarily mount the
  // instance onto window, import components to enhance it, then remove it to
  // avoid polluting global namespace.
  // You can mutate PrismObject: registering plugins, deleting languages... As
  // long as you don't re-assign it
  const PrismBefore = globalThis.Prism;
  globalThis.Prism = PrismObject;
  additionalLanguages.forEach((lang) => {
    if (lang === 'php') {
      // eslint-disable-next-line global-require
      require('prismjs/components/prism-markup-templating.js');
    }
    // eslint-disable-next-line global-require, import/no-dynamic-require
    require(`prismjs/components/prism-${lang}`);
  });
  // Custom Sun grammar for ```sun fences (see ./prism-sun.js). Must run
  // while globalThis.Prism is still mounted (same contract as the
  // prismjs components above); no `additionalLanguages` entry needed.
  // eslint-disable-next-line global-require
  require('./prism-sun');
  // Clean up and eventually restore former globalThis.Prism object (if any)
  delete globalThis.Prism;
  if (typeof PrismBefore !== 'undefined') {
    globalThis.Prism = PrismObject;
  }
}
