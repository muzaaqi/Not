import { createMiddleware, createStart } from '@tanstack/react-start'
import { withWebSecurityHeaders } from './lib/security-headers'

const securityHeadersMiddleware = createMiddleware().server(async ({ next }) => {
	try {
		const result = await next()
		return {
			...result,
			response: withWebSecurityHeaders(result.response),
		}
	} catch (error) {
		if (error instanceof Response) {
			throw withWebSecurityHeaders(error)
		}
		throw error
	}
})

export const startInstance = createStart(() => ({
	requestMiddleware: [securityHeadersMiddleware],
}))
