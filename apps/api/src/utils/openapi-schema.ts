import { z } from 'zod'

const SAFE_INTEGER = Number.MAX_SAFE_INTEGER

type JsonSchemaNode = Record<string, unknown>

/** Removes the noise Zod adds so generated clients stay readable (the format keyword already says it all). */
function clean(node: unknown): unknown {
	if (Array.isArray(node)) return node.map(clean)
	if (node === null || typeof node !== 'object') return node
	const result: JsonSchemaNode = {}
	for (const [key, value] of Object.entries(node)) {
		if (key === 'pattern' && 'format' in node) continue
		if ((key === 'minimum' && value === -SAFE_INTEGER) || (key === 'maximum' && value === SAFE_INTEGER))
			continue
		result[key] = clean(value)
	}
	return result
}

/**
 * Converts a Zod schema to the JSON Schema object embedded in the OpenAPI spec.
 * Drops the per-schema "$schema" keyword (OpenAPI 3.1 declares the dialect once), format patterns
 * and the safe-integer bounds.
 *
 * Used in: src/app.ts (openapi mapJsonSchema)
 */
export function toOpenApiSchema(schema: Parameters<typeof z.toJSONSchema>[0]) {
	const { $schema: _dialect, ...rest } = z.toJSONSchema(schema, { io: 'output' }) as JsonSchemaNode
	return clean(rest)
}
