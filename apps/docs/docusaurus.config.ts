import type {Config} from '@docusaurus/types';
import type * as Preset from '@docusaurus/preset-classic';

const config: Config = {
  title: 'Apollo',
  tagline: 'Apollo documentation',
  favicon: 'img/favicon.svg',

  // Served from the domain root (local `serve` and any root deployment).
  // If this is ever deployed as a GitHub Pages *project* site instead,
  // baseUrl must become '/apollo/' — see plan D2 (deployment is gated).
  url: 'https://williammgalvin.github.io',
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
          ],
        },
      ],
      copyright: `Copyright © ${new Date().getFullYear()} William Galvin. Built with Docusaurus.`,
    },
  } satisfies Preset.ThemeConfig,
};

export default config;
