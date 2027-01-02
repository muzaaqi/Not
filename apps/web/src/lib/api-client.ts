import { type Treaty, treaty } from '@elysia/eden'
import type { NotApiRoutes } from '@not/api/app-type'
import { getWebApiUrl } from './env'
import { WEB_STRINGS } from './strings'

type RouteMap = Record<string, unknown>

type ParamKeys<Route extends RouteMap> = Extract<keyof Route, `:${string}`>

type ParamClient<Route extends RouteMap> = [ParamKeys<Route>] extends [never]
	? unknown
	: (
			params: {
				[Key in ParamKeys<Route> as Key extends `:${infer Name}` ? Name : never]: string | number
			},
		) => Route[ParamKeys<Route>] extends RouteMap ? TreatyClient<Route[ParamKeys<Route>]> : unknown

type TreatyClient<Route extends RouteMap> = Treaty.Sign<Route> & {
	[Key in keyof Route as Key extends `:${string}` ? never : Key]: Route[Key] extends RouteMap
		? Treaty.Sign<Route>[Key & keyof Treaty.Sign<Route>] & ParamClient<Route[Key]>
		: Treaty.Sign<Route>[Key & keyof Treaty.Sign<Route>]
} & ParamClient<Route>

export type NotApiClient = TreatyClient<NotApiRoutes>

export class ApiError extends Error {
	readonly status: number
	readonly currentVersion?: number

	constructor(status: number, message: string, currentVersion?: number) {
		super(message)
		this.name = 'ApiError'
		this.status = status
		this.currentVersion = currentVersion
	}
}

export function isVersionConflictError(error: unknown): boolean {
	return (
		error instanceof ApiError &&
		error.status === 409 &&
		error.message.toLowerCase().includes('version conflict')
	)
}

export type EdenErrorPayload = {
	status: number
	value: unknown
}

export type EdenResult<Data> = {
	data: Data | null
	error: EdenErrorPayload | null
}

function extractErrorDetails(value: unknown): { message: string; currentVersion?: number } {
	if (typeof value === 'object' && value !== null) {
		const record = value as Record<string, unknown>
		const message =
			typeof record.error === 'string' && record.error.trim().length > 0
				? record.error
				: WEB_STRINGS.errors.requestFailed
		const currentVersion =
			typeof record.current_version === 'number' &&
			Number.isInteger(record.current_version) &&
			record.current_version >= 0
				? record.current_version
				: undefined
		return { message, currentVersion }
	}
	return { message: WEB_STRINGS.errors.requestFailed }
}

export function unwrapApiResponse<Data>(result: EdenResult<Data>): Data {
	if (result.error) {
		const { message, currentVersion } = extractErrorDetails(result.error.value)
		throw new ApiError(result.error.status, message, currentVersion)
	}
	if (result.data === null || result.data === undefined) {
		throw new ApiError(500, WEB_STRINGS.errors.requestFailed)
	}
	return result.data
}

export function createApiClient(baseUrl: string, fetcher?: typeof fetch): NotApiClient {
	return treaty(baseUrl, {
		fetch: {
			credentials: 'include',
		},
		...(fetcher ? { fetcher } : {}),
	}) as unknown as NotApiClient
}

type ProjectsGetResponse = NonNullable<Awaited<ReturnType<NotApiClient['projects']['get']>>['data']>
export type WebProject = ProjectsGetResponse['items'][number]

let cachedClient: NotApiClient | undefined

export function getApiClient(): NotApiClient {
	if (!cachedClient) {
		cachedClient = createApiClient(getWebApiUrl())
	}
	return cachedClient
}
