export interface StoredAttachment {
	bytes: Uint8Array
	contentType: string
}

export interface AttachmentStorage {
	put(key: string, bytes: Uint8Array, contentType: string): Promise<void>
	get(key: string): Promise<StoredAttachment | null>
	delete(key: string): Promise<void>
}

export class MemoryAttachmentStorage implements AttachmentStorage {
	private readonly store = new Map<string, StoredAttachment>()

	async put(key: string, bytes: Uint8Array, contentType: string): Promise<void> {
		this.store.set(key, { bytes: new Uint8Array(bytes), contentType })
	}

	async get(key: string): Promise<StoredAttachment | null> {
		const entry = this.store.get(key)
		if (!entry) {
			return null
		}
		return { bytes: new Uint8Array(entry.bytes), contentType: entry.contentType }
	}

	async delete(key: string): Promise<void> {
		this.store.delete(key)
	}
}

export interface R2BucketLike {
	put(
		key: string,
		value: ArrayBuffer | Uint8Array,
		options?: { httpMetadata?: { contentType?: string } },
	): Promise<unknown>
	get(
		key: string,
	): Promise<{ arrayBuffer(): Promise<ArrayBuffer>; httpMetadata?: { contentType?: string } } | null>
	delete(key: string): Promise<void>
}

export class R2AttachmentStorage implements AttachmentStorage {
	constructor(private readonly bucket: R2BucketLike) {}

	async put(key: string, bytes: Uint8Array, contentType: string): Promise<void> {
		await this.bucket.put(key, bytes, { httpMetadata: { contentType } })
	}

	async get(key: string): Promise<StoredAttachment | null> {
		const object = await this.bucket.get(key)
		if (!object) {
			return null
		}
		const buffer = await object.arrayBuffer()
		return {
			bytes: new Uint8Array(buffer),
			contentType: object.httpMetadata?.contentType ?? 'application/octet-stream',
		}
	}

	async delete(key: string): Promise<void> {
		await this.bucket.delete(key)
	}
}
