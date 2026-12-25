export const PG_UNIQUE_VIOLATION = '23505'
export const PG_RAISE_EXCEPTION = 'P0001'
const MAX_ERROR_CAUSE_DEPTH = 5

export function findPgError(error: unknown, depth = 0): { code: string; message: string } | null {
	if (typeof error !== 'object' || error === null || depth > MAX_ERROR_CAUSE_DEPTH) return null
	if ('code' in error && typeof error.code === 'string') {
		const message = 'message' in error && typeof error.message === 'string' ? error.message : ''
		return { code: error.code, message }
	}
	if ('cause' in error) return findPgError(error.cause, depth + 1)
	return null
}

export function isUniqueViolation(error: unknown): boolean {
	return findPgError(error)?.code === PG_UNIQUE_VIOLATION
}
