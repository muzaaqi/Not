import { builtinModules } from 'node:module'
import { aot } from 'elysia/plugin/aot/esbuild'
import * as esbuild from 'esbuild'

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
	plugins: [aot('src/worker.ts', { target: 'workerd' })],
})
console.log('Built dist/worker.js')
