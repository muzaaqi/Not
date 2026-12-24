// Entry point for Bun and Docker.
import { createApp } from './app'
import { pooledProvider } from './db/client'
import { validateApiConfig } from './utils/env'

const config = validateApiConfig(process.env)
createApp(pooledProvider(config.databaseUrl), { corsOrigins: config.corsOrigins }).listen({
	port: config.port,
	hostname: '0.0.0.0',
})
console.log(`API listening on :${config.port}`)
