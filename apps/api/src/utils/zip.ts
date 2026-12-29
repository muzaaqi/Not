const textEncoder = new TextEncoder()

const crcTable = (() => {
	const table = new Uint32Array(256)
	for (let index = 0; index < 256; index += 1) {
		let value = index
		for (let bit = 0; bit < 8; bit += 1) {
			value = (value & 1) !== 0 ? 0xedb88320 ^ (value >>> 1) : value >>> 1
		}
		table[index] = value >>> 0
	}
	return table
})()

export function crc32(bytes: Uint8Array): number {
	let crc = 0xffffffff
	for (let index = 0; index < bytes.length; index += 1) {
		const byte = bytes[index] ?? 0
		const tableValue = crcTable[(crc ^ byte) & 0xff] ?? 0
		crc = (tableValue ^ (crc >>> 8)) >>> 0
	}
	return (crc ^ 0xffffffff) >>> 0
}

export function sanitizeZipSegment(raw: string, fallback: string): string {
	let cleaned = ''
	for (let index = 0; index < raw.length; index += 1) {
		const code = raw.charCodeAt(index)
		if (code < 0x20 || code === 0x7f) continue
		cleaned += raw[index]
	}
	cleaned = cleaned
		.replaceAll('../', '')
		.replaceAll('..\\', '')
		.replaceAll('/', '-')
		.replaceAll('\\', '-')
		.replace(/[:*?"<>|]/g, '-')
		.trim()
		.replace(/^\.+|\.+$/g, '')
		.replace(/-+/g, '-')
		.slice(0, 80)
	return cleaned.length > 0 ? cleaned : fallback
}

export function deduplicateZipPath(path: string, usedPaths: Set<string>): string {
	if (!usedPaths.has(path)) {
		usedPaths.add(path)
		return path
	}
	const dotIndex = path.lastIndexOf('.')
	const slashIndex = path.lastIndexOf('/')
	const hasExtension = dotIndex > slashIndex
	const base = hasExtension ? path.slice(0, dotIndex) : path
	const extension = hasExtension ? path.slice(dotIndex) : ''

	let suffix = 2
	while (usedPaths.has(`${base}-${suffix}${extension}`)) {
		suffix += 1
	}
	const uniquePath = `${base}-${suffix}${extension}`
	usedPaths.add(uniquePath)
	return uniquePath
}

export type ZipEntryInput = {
	path: string
	content: string | Uint8Array
}

export function buildZipArchive(entries: ZipEntryInput[]): Uint8Array {
	if (entries.length > 0xffff) {
		throw new Error(`ZIP archive exceeds maximum supported entry count (${0xffff})`)
	}
	const localParts: Uint8Array[] = []
	const centralParts: Uint8Array[] = []
	let offset = 0

	for (const entry of entries) {
		const nameBytes = textEncoder.encode(entry.path)
		const dataBytes = typeof entry.content === 'string' ? textEncoder.encode(entry.content) : entry.content
		const checksum = crc32(dataBytes)

		const localHeader = new Uint8Array(30 + nameBytes.length)
		const localView = new DataView(localHeader.buffer)
		localView.setUint32(0, 0x04034b50, true)
		localView.setUint16(4, 20, true)
		localView.setUint16(6, 0x0800, true)
		localView.setUint16(8, 0, true)
		localView.setUint16(10, 0, true)
		localView.setUint16(12, 0, true)
		localView.setUint32(14, checksum, true)
		localView.setUint32(18, dataBytes.length, true)
		localView.setUint32(22, dataBytes.length, true)
		localView.setUint16(26, nameBytes.length, true)
		localView.setUint16(28, 0, true)
		localHeader.set(nameBytes, 30)

		const centralHeader = new Uint8Array(46 + nameBytes.length)
		const centralView = new DataView(centralHeader.buffer)
		centralView.setUint32(0, 0x02014b50, true)
		centralView.setUint16(4, 20, true)
		centralView.setUint16(6, 20, true)
		centralView.setUint16(8, 0x0800, true)
		centralView.setUint16(10, 0, true)
		centralView.setUint16(12, 0, true)
		centralView.setUint16(14, 0, true)
		centralView.setUint32(16, checksum, true)
		centralView.setUint32(20, dataBytes.length, true)
		centralView.setUint32(24, dataBytes.length, true)
		centralView.setUint16(28, nameBytes.length, true)
		centralView.setUint16(30, 0, true)
		centralView.setUint16(32, 0, true)
		centralView.setUint16(34, 0, true)
		centralView.setUint16(36, 0, true)
		centralView.setUint32(38, 0, true)
		centralView.setUint32(42, offset, true)
		centralHeader.set(nameBytes, 46)

		localParts.push(localHeader, dataBytes)
		centralParts.push(centralHeader)
		offset += localHeader.length + dataBytes.length
	}

	const centralDirectorySize = centralParts.reduce((total, part) => total + part.length, 0)
	const endRecord = new Uint8Array(22)
	const endView = new DataView(endRecord.buffer)
	endView.setUint32(0, 0x06054b50, true)
	endView.setUint16(4, 0, true)
	endView.setUint16(6, 0, true)
	endView.setUint16(8, entries.length, true)
	endView.setUint16(10, entries.length, true)
	endView.setUint32(12, centralDirectorySize, true)
	endView.setUint32(16, offset, true)
	endView.setUint16(20, 0, true)

	const totalSize = offset + centralDirectorySize + endRecord.length
	const output = new Uint8Array(totalSize)
	let cursor = 0
	for (const part of localParts) {
		output.set(part, cursor)
		cursor += part.length
	}
	for (const part of centralParts) {
		output.set(part, cursor)
		cursor += part.length
	}
	output.set(endRecord, cursor)
	return output
}
