import type {Config} from '@docusaurus/types';
import type * as Preset from '@docusaurus/preset-classic';
import {themes} from 'prism-react-renderer';

const config: Config = {
  title: 'Apollo',
  tagline:
    'Control smart lights with Sun scripts, an HTTP API, and a dashboard',
  favicon: 'img/favicon.svg',

  // Hosted on Vercel (see /vercel.json at the repo root) at
  // https://apollo.williamgalvin.me, served from the domain root. `url`
  // is only used for canonical/OpenGraph/sitemap URLs; preview builds
  // override it from the Vercel environment.
  url: process.env.VERCEL_PROJECT_PRODUCTION_URL
    ? `https://${process.env.VERCEL_PROJECT_PRODUCTION_URL}`
    : process.env.VERCEL_URL
      ? `https://${process.env.VERCEL_URL}`
      : 'https://apollo.williamgalvin.me',
  baseUrl: '/',

  organizationName: 'WilliammGalvin',
  projectName: 'apollo',

  onBrokenLinks: 'throw',

  i18n: {
    defaultLocale: 'en',
    locales: ['en'],
  },

  presets: [
    [
      '@docusaurus/preset-classic',
      {
        docs: {
          // One docs tree for the whole site: the authored pages and
          // the canonical Sun spec (docs/sun-language.md) live side by
          // side in the repo-root docs/ directory. `include` lists
          // exactly those pages so docs/superpowers/ (plans and specs
          // for contributors) is never published.
          path: '../../docs',
          routeBasePath: 'docs',
          include: [
            'intro.md',
            'quickstart.md',
            'sun-examples.md',
            'sun-language.md',
            'architecture.md',
            'drivers-and-c-interface.md',
            'apis.md',
            'editors.md',
          ],
          exclude: ['superpowers/**'],
          sidebarPath: './sidebars.js',
          editUrl: ({docPath}: {docPath: string}) =>
            `https://github.com/WilliammGalvin/apollo/blob/main/docs/${docPath}`,
        },
        blog: false,
        theme: {
          customCss: ['./src/css/custom.css'],
        },
      } satisfies Preset.Options,
    ],
  ],

  themes: [
    [
      '@easyops-cn/docusaurus-search-local',
      {
        hashed: true,
        indexBlog: false,
        // Pages live in the repo-root docs/ tree (see preset docs.path).
        docsDir: '../../docs',
        docsRouteBasePath: 'docs',
      },
    ],
  ],

  plugins: [],

  themeConfig: {
    // Default social card for link unfurls (1200x630, static/img/).
    image: 'img/social-card.png',
    // Code highlighting must follow the paper/ink theme: a light theme in
    // light mode (the preset default renders a dark palette in both modes,
    // clashing with the paper background). The matching canvas colors come
    // from --prism-background-color in src/css/custom.css.
    prism: {
      theme: themes.github,
      darkTheme: themes.dracula,
    },
    colorMode: {
      defaultMode: 'light',
      respectPrefersColorScheme: true,
      disableSwitch: false,
    },
    navbar: {
      title: 'Apollo',
      logo: {
        alt: 'Apollo logo',
        src: 'img/logo.svg',
        srcDark: 'img/logo-dark.svg',
      },
      items: [
        {
          to: '/docs/intro',
          label: 'Docs',
          position: 'left',
        },
      ],
    },
    footer: {
      style: 'dark',
      links: [
        {
          title: 'Docs',
          items: [
            {
              label: 'Apollo overview',
              to: '/docs/intro',
            },
            {
              label: 'Quickstart',
              to: '/docs/quickstart',
            },
            {
              label: 'Write Sun scenes',
              to: '/docs/sun-examples',
            },
            {
              label: 'Sun language reference',
              to: '/docs/sun-language',
            },
            {
              label: 'Architecture',
              to: '/docs/architecture',
            },
            {
              label: 'Drivers and the C interface',
              to: '/docs/drivers-and-c-interface',
            },
            {
              label: 'APIs',
              to: '/docs/apis',
            },
            {
              label: 'Editors and LSP',
              to: '/docs/editors',
            },
          ],
        },
        {
          title: 'Project',
          items: [
            {
              label: 'GitHub repository',
              href: 'https://github.com/WilliammGalvin/apollo',
            },
            {
              label: 'Changelog',
              href: 'https://github.com/WilliammGalvin/apollo/blob/main/CHANGELOG.md',
            },
          ],
        },
      ],
      copyright: `Copyright © ${new Date().getFullYear()} William Galvin. Built with Docusaurus.`,
    },
  } satisfies Preset.ThemeConfig,
};

export default config;
