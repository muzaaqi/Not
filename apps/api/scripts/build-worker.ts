import { builtinModules } from 'node:module'
import { aot } from 'elysia/plugin/aot/esbuild'
import * as esbuild from 'esbuild'

const zodRootImportPlugin: esbuild.Plugin = {
	name: 'zod-root-import',
	setup(build) {
		build.onResolve({ filter: /^zod\/v4$/ }, (args) =>
			build.resolve('zod', { kind: args.kind, resolveDir: args.resolveDir }),
		)
	},
}

const cloudflareExternalPlugin: esbuild.Plugin = {
	name: 'cloudflare-external',
	setup(build) {
		build.onResolve({ filter: /^cloudflare:/ }, (args) => ({
			path: args.path,
			external: true,
		}))
	},
}

await esbuild.build({
	entryPoints: ['src/worker.ts'],
	bundle: true,
	format: 'esm',
	outfile: 'dist/worker.js',
	conditions: ['workerd', 'worker', 'browser', 'import'],
	platform: 'browser',
	target: 'esnext',
	// Node built-ins are provided by the nodejs_compat flag; wrangler resolves them.
	external: ['node:*', 'cloudflare:*', ...builtinModules],
	plugins: [cloudflareExternalPlugin, zodRootImportPlugin, aot('src/worker-app.ts', { target: 'workerd' })],
})
console.log('Built dist/worker.js')
