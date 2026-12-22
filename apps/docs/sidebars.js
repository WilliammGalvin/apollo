// @ts-check

/** @type {import('@docusaurus/plugin-content-docs').SidebarsConfig} */
const sidebars = {
  docsSidebar: [
    {
      type: 'category',
      label: 'Start here',
      link: {
        type: 'generated-index',
        title: 'Start here',
        description:
          'Install Apollo, run your first scene, meet the shipped drivers, and set up your editor.',
      },
      collapsed: false,
      items: [
        {type: 'doc', id: 'intro', label: 'Apollo overview'},
        {type: 'doc', id: 'quickstart', label: 'Quickstart'},
        {type: 'doc', id: 'drivers-and-devices', label: 'Drivers & devices'},
        {type: 'doc', id: 'editors', label: 'Editors & LSP'},
      ],
    },
    {
      type: 'category',
      label: 'Writing Sun',
      link: {
        type: 'generated-index',
        title: 'Writing Sun',
        description:
          'Declare devices, send commands to groups, build routines from waits and loops, and run branches in parallel.',
      },
      collapsed: false,
      items: [
        {type: 'doc', id: 'sun-examples', label: 'Write Sun scenes'},
        {type: 'doc', id: 'groups-waits-loops', label: 'Groups, waits & loops'},
        {type: 'doc', id: 'parallel-scenes', label: 'Parallel scenes'},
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
      link: {
        type: 'generated-index',
        title: 'Under the hood',
        description:
          'How a command travels from a scene to a device, how the scheduler orders concurrent work, and how to add hardware of your own.',
      },
      collapsed: false,
      items: [
        {type: 'doc', id: 'architecture', label: 'Architecture'},
        {
          type: 'doc',
          id: 'scheduler-and-concurrency',
          label: 'Scheduler & concurrency',
        },
        {type: 'doc', id: 'add-your-own-device', label: 'Add your own device'},
      ],
    },
  ],
};

export default sidebars;
