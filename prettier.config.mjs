import prettierConfig from '@froko/prettier-config'

export default {
  ...prettierConfig,
  overrides: [
    ...(prettierConfig.overrides ?? []),
    {
      files: '.releaserc',
      options: {
        parser: 'json',
      },
    },
  ],
}
