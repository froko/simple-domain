// @ts-check
import { defineConfig } from 'astro/config'
import starlight from '@astrojs/starlight'
import remarkPlantuml from './src/plugins/remark-plantuml.mjs'

// https://astro.build/config
export default defineConfig({
  // Keep outDir inside the project root. Astro stages image originals in a
  // fallback `.astro/` dir when outDir is outside cwd, which breaks image
  // optimization on a clean cache (e.g. in CI).
  outDir: './dist',
  site: 'https://froko.github.io',
  base: 'simple-domain',
  markdown: {
    remarkPlugins: [remarkPlantuml],
  },
  image: {
    service: {
      entrypoint: 'astro/assets/services/sharp',
    },
  },
  integrations: [
    starlight({
      title: 'SimpleDomain',
      social: [
        {
          icon: 'github',
          label: 'GitHub',
          href: 'https://github.com/froko/simple-domain',
        },
      ],
      sidebar: [
        {
          label: 'Getting Started',
          link: 'getting-started',
        },
        {
          label: 'Documentation',
          items: [{ autogenerate: { directory: 'documentation' } }],
        },
        {
          label: 'References',
          link: 'references',
        },
      ],
    }),
  ],
})
