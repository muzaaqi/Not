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
