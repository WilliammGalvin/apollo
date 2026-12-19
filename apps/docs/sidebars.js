// @ts-check

/** @type {import('@docusaurus/plugin-content-docs').SidebarsConfig} */
const sidebars = {
  docsSidebar: [
    {
      type: 'category',
      label: 'Getting started',
      link: null,
      collapsed: false,
      items: [
        {type: 'doc', id: 'intro', label: 'Apollo overview'},
        {type: 'doc', id: 'quickstart', label: 'Quickstart'},
      ],
    },
    {
      type: 'category',
      label: 'Sun',
      link: null,
      collapsed: false,
      items: [
        {type: 'doc', id: 'sun-examples', label: 'Write Sun scenes'},
        {
          type: 'doc',
          id: 'sun-language',
          label: 'Sun language reference',
        },
      ],
    },
    {
      type: 'category',
      label: 'Under the hood',
      link: null,
      collapsed: false,
      items: [
        {type: 'doc', id: 'architecture', label: 'Architecture'},
        {
          type: 'doc',
          id: 'drivers-and-c-interface',
          label: 'Drivers and the C interface',
        },
        {type: 'doc', id: 'apis', label: 'APIs'},
        {type: 'doc', id: 'editors', label: 'Editors and LSP'},
      ],
    },
  ],
};

export default sidebars;
