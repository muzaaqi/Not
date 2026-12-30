import { mkdir, writeFile } from 'node:fs/promises'
import { createApp } from '../src/app'

function normalizeNullableEnums(node: unknown): unknown {
	if (Array.isArray(node)) return node.map(normalizeNullableEnums)
	if (node === null || typeof node !== 'object') return node
	const source = node as Record<string, unknown>
	const normalized: Record<string, unknown> = {}
	for (const [key, value] of Object.entries(source)) {
		normalized[key] = normalizeNullableEnums(value)
	}
	if (
		Array.isArray(normalized.type) &&
		normalized.type.includes('null') &&
		Array.isArray(normalized.enum) &&
		!normalized.enum.includes(null)
	) {
		const nonNullTypes = normalized.type.filter((item) => item !== 'null')
		const { type: _type, enum: enumValues, ...rest } = normalized
		return {
			...rest,
			anyOf: [
				{
					...(nonNullTypes.length === 1 ? { type: nonNullTypes[0] } : { type: nonNullTypes }),
					enum: enumValues,
				},
				{ type: 'null' },
			],
		}
	}
	return normalized
}

const app = createApp(async () => {
	throw new Error('The spec export must not touch the database')
})
const response = await app.handle(new Request('http://localhost/openapi/json'))
if (!response.ok) throw new Error(`Spec endpoint returned ${response.status}`)
const spec = normalizeNullableEnums(await response.json())

const outputUrl = new URL('../../../packages/api-spec/openapi.json', import.meta.url)
await mkdir(new URL('.', outputUrl), { recursive: true })
await writeFile(outputUrl, `${JSON.stringify(spec, null, 2)}\n`)
console.log('Wrote packages/api-spec/openapi.json')
