import { plugin as shadcn } from '@shadcn/lint'
import tsParser from '@typescript-eslint/parser'

export default [
	{
		ignores: [
			'dist/**',
			'node_modules/**',
			'**/*.d.ts',
			'src/routeTree.gen.ts',
			'.wrangler/**',
			'.tanstack/**',
		],
	},
	{
		files: ['src/**/*.{ts,tsx,js,jsx}'],
		languageOptions: {
			parser: tsParser,
			parserOptions: {
				ecmaFeatures: { jsx: true },
				sourceType: 'module',
			},
		},
		plugins: { shadcn },
		rules: {
			'shadcn/no-restyle': ['error', { allow: ['layout'] }],
			'shadcn/no-raw-colors': 'error',
			'shadcn/no-arbitrary-values': 'error',
			'shadcn/no-inline-styles': 'error',
			'shadcn/no-unknown-classes': 'error',
			'shadcn/require-static-classes': 'error',
		},
	},
	{
		files: ['src/components/ui/**'],
		rules: {
			'shadcn/no-restyle': 'off',
			'shadcn/no-arbitrary-values': 'off',
			'shadcn/require-static-classes': 'off',
			'shadcn/no-inline-styles': 'off',
			'shadcn/no-unknown-classes': 'off',
			'shadcn/no-raw-colors': 'off',
		},
	},
]
