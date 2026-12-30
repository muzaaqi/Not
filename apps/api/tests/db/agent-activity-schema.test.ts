import { describe, expect, it } from 'bun:test'
import { getTableColumns, getTableName } from 'drizzle-orm'
import {
	agentActivityActionEnum,
	agentActivityEntityEnum,
	agentActivityLog,
	mcpIdempotencyKeys,
} from '../../src/db/schema/agent-activity'

describe('agent-activity schema', () => {
	it('defines agent_activity_log with expected columns and enum values', () => {
		expect(getTableName(agentActivityLog)).toBe('agent_activity_log')
		const columns = getTableColumns(agentActivityLog)
		expect(columns.beforeSnapshot.name).toBe('before_snapshot')
		expect(columns.afterSnapshot.name).toBe('after_snapshot')
		expect(columns.revertedAt.name).toBe('reverted_at')
		expect(columns.apiKeyId.name).toBe('api_key_id')
		expect(columns.apiKeyLabel.name).toBe('api_key_label')
		expect(agentActivityActionEnum.enumValues).toEqual([
			'create_project',
			'update_project',
			'delete_project',
			'create_task',
			'update_task',
			'move_task',
			'duplicate_task',
			'reorder_tasks',
			'delete_task',
			'create_note',
			'update_note',
			'append_to_note',
			'move_note',
			'restore_note_revision',
			'delete_note',
			'link_task_note',
			'unlink_task_note',
		])
		expect(agentActivityEntityEnum.enumValues).toEqual(['project', 'task', 'note', 'link'])
	})

	it('defines mcp_idempotency_keys with expected columns', () => {
		expect(getTableName(mcpIdempotencyKeys)).toBe('mcp_idempotency_keys')
		const columns = getTableColumns(mcpIdempotencyKeys)
		expect(columns.idempotencyKey.name).toBe('idempotency_key')
		expect(columns.toolName.name).toBe('tool_name')
		expect(columns.requestHash.name).toBe('request_hash')
		expect(columns.responseJson.name).toBe('response_json')
		expect(columns.expiresAt.name).toBe('expires_at')
	})
})
