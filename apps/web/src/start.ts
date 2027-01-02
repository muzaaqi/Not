import { createMiddleware, createStart } from '@tanstack/react-start'
import { applyWebSecurityHeaders } from './lib/security-headers'

const securityHeadersMiddleware = createMiddleware().server(async ({ next }) => {
	const result = await next()
	applyWebSecurityHeaders(result.response.headers)
	return result
})

export const startInstance = createStart(() => ({
	requestMiddleware: [securityHeadersMiddleware],
}))
