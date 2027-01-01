# Not Plugin for Antigravity

Packages the `not-mcp` workflow skill with the Not brand icon and display name so Not skills appear cleanly in the Antigravity slash menu.

## Install

Copy this folder into your Antigravity plugins directory:

- **Windows (PowerShell):**

  ```powershell
  Copy-Item -Recurse -Force "plugins\not-antigravity" "$env:USERPROFILE\.gemini\config\plugins\not"
  ```
- **macOS / Linux:**

  ```bash
  cp -r plugins/not-antigravity ~/.gemini/config/plugins/not
  ```

Refresh or restart Antigravity if the plugin does not appear immediately.

Antigravity uses `Authorization: Bearer not_<key>` API keys (created under **Settings -> Agent API keys**). For Claude web and Gemini OAuth setup, see [MCP Agents Guide](../../docs/guides/mcp-agents.md).
