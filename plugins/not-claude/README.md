# Not

Manage Not projects, tasks, subtasks, Markdown notes, and links directly from a conversation with Claude.

## Connect

Add `https://api.not.muzone.my.id/mcp` as a custom connector in Claude web (`claude.ai`). Leave Client ID and Client secret empty to use Dynamic Client Registration, sign in with Google, and approve the requested scopes. Manage or revoke connected apps under **Settings -> Connected apps** in the Not mobile app. See [MCP Agents Guide](../../docs/guides/mcp-agents.md) for full details.

## Use it

Ask Claude to restore your project context with `get_project_state`, create or update tasks and subtasks with curated card colors, write and revise Markdown notes, link notes to tasks, and search across all accessible projects. The bundled `not-mcp` skill guides Claude to check project state first, pass `expected_version` for safe updates, and use `dry_run` before destructive changes.

## Data

The plugin sends only the project, task, note, and link fields required by your requests to your Not account through `https://api.not.muzone.my.id/mcp`. It stores no credentials or workspace data inside the plugin files.
