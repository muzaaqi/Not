// Exports the OpenAPI spec without a database. Output is committed, and CI fails if it is stale.
import { mkdir, writeFile } from 'node:fs/promises'
import { createApp } from '../src/app'

const app = createApp(async () => {
	throw new Error('The spec export must not touch the database')
})
const response = await app.handle(new Request('http://localhost/openapi/json'))
if (!response.ok) throw new Error(`Spec endpoint returned ${response.status}`)
const spec = await response.json()

const outputUrl = new URL('../../../packages/api-spec/openapi.json', import.meta.url)
await mkdir(new URL('.', outputUrl), { recursive: true })
await writeFile(outputUrl, `${JSON.stringify(spec, null, 2)}\n`)
console.log('Wrote packages/api-spec/openapi.json')
