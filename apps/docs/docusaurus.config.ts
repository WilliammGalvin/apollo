import type {Config} from '@docusaurus/types';
import type * as Preset from '@docusaurus/preset-classic';
import {themes} from 'prism-react-renderer';

const config: Config = {
  title: 'Apollo',
  tagline:
    'Control smart lights with Sun scripts, an HTTP API, and a dashboard',
  favicon: 'img/favicon.svg',

  // Hosted on Vercel (see /vercel.json at the repo root), served from the
  // domain root. `url` is only used for canonical/OpenGraph/sitemap URLs;
  // derive it from the build environment rather than hard-coding a domain.
  // The local fallback keeps `npm run build`/`serve` working off Vercel.
  url: process.env.VERCEL_PROJECT_PRODUCTION_URL
    ? `https://${process.env.VERCEL_PROJECT_PRODUCTION_URL}`
    : process.env.VERCEL_URL
      ? `https://${process.env.VERCEL_URL}`
      : 'https://williammgalvin.github.io',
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
          routeBasePath: 'docs',
          sidebarPath: './sidebars.js',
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
      },
    ],
  ],

  plugins: [
    [
      '@docusaurus/plugin-content-docs',
      {
        id: 'spec',
        path: '../../docs',
        routeBasePath: 'spec',
        include: ['sun-language.md'],
        sidebarPath: './sidebarsSpec.js',
        editUrl: ({docPath}: {docPath: string}) =>
          `https://github.com/WilliammGalvin/apollo/blob/main/docs/${docPath}`,
      },
    ],
  ],

  themeConfig: {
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
        {to: '/spec/sun-language', label: 'Sun spec', position: 'left'},
      ],
    },
    footer: {
      style: 'dark',
      links: [
        {
          title: 'Docs',
          items: [
            {
              label: 'Introduction',
              to: '/docs/intro',
            },
            {
              label: 'Quickstart',
              to: '/docs/quickstart',
            },
            {
              label: 'Sun in practice',
              to: '/docs/sun-examples',
            },
            {
              label: 'APIs',
              to: '/docs/apis',
            },
            {
              label: 'Sun language spec',
              to: '/spec/sun-language',
            },
          ],
        },
        {
          title: 'Project',
          items: [
            {
              label: 'GitHub repository',
              href: 'https://github.com/williammgalvin/apollo',
            },
            {
              label: 'Changelog',
              href: 'https://github.com/williammgalvin/apollo/blob/main/CHANGELOG.md',
            },
          ],
        },
      ],
      copyright: `Copyright © ${new Date().getFullYear()} William Galvin. Built with Docusaurus.`,
    },
  } satisfies Preset.ThemeConfig,
};

export default config;
