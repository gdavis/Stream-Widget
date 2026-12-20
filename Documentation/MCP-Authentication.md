# Stream Widget MCP authentication

**Status: built into the Stream Widget app, live testing in progress.** The approval flow works with Claude Code, and saved approvals survive a restart and a rebuild. Codex connects with a saved approval and publishes, but doesn't show the server's instructions to its model. See the [checklist](#live-checks).

**Goal.** Codex and Claude Code connect without copied tokens or environment variables. Each new client needs one approval from the person at the Mac, and any client can be revoked on its own.

## How it works

```text
Codex or Claude Code ── runs ──▶ StreamWidget --mcp-headers ── Unix socket ──▶ Stream Widget
        ▲                                                                          │
        │                                              identify caller, check or ask for approval
        │                                                                          │
        └──────────── {"Authorization":"Bearer …"} on stdout ◀─────────────────────┘
        │
        └── authenticated Streamable HTTP ──▶ http://127.0.0.1:8787/mcp
```

1. The client runs the app's own executable with `--mcp-headers`. This helper mode opens no window and never reads the Keychain.
2. The helper connects to a socket in the user's private temporary directory. The app confirms that the peer has the same user and code signature.
3. The app walks up the helper's parent processes, skips shells, and takes the first remaining process as the client. It reads the client's code signature from macOS.
4. A remembered client gets a token at once. Otherwise the app shows a prompt with the client's path, signing identifier, team and launch chain.
5. The server checks the token on every request.

| Item | Behavior |
| --- | --- |
| Signed client | Matched by team and signing identifier. The approval survives updates that move the executable. |
| Unsigned client | Matched by exact path. The prompt says the publisher is unverified. |
| Script runtime such as `node` or `python` | **Allow Once** only. The signature identifies the runtime, not the script. |
| **Allow Once** | Covers one connection attempt. The client must ask again when it reconnects. The issued token works until the server stops or the client is removed. |
| Token | Random, separate for each approval, held in memory and replaced when the server restarts. |
| Saved approvals | One Keychain item, readable only by apps signed with this app's access group. Contains client identities, never tokens. |
| Keychain failure | The server stops with an error. It does not treat a failed read as an empty list. |
| Revocation | Invalidates that client's token and ends its sessions. Other clients stay connected. |

The client has about 7 seconds to receive an answer, because both clients stop the helper after 10. The prompt stays up for 90 seconds in total. An alert appears when the client stops waiting, and another after a late approval says to reconnect. After a timeout, **Always Allow** still saves the approval, and **Allow Once** applies to that client's next connection within 2 minutes. Either way, the client must reconnect. Claude Code may report the timeout as `Dynamic Client Registration rejected (HTTP 404)`, because it tries OAuth after the 401.

## What this protects against

- Other macOS accounts cannot open the socket, and requests without a valid token get HTTP 401.
- Unknown programs running as you must be approved first.
- Other programs cannot add an approval by editing preferences or reading the Keychain item.

**It does not stop malware running as you.** Parent processes are good evidence of who is asking, not proof:

- Anything an approved client runs can request a token as that client. This includes shell commands run by an agent.
- A program can start the helper and then replace itself with an approved client, or run an approved client with its own configuration.
- Debug builds allow debuggers to attach. Use a Release build outside development.

This is acceptable for now because a token only permits `greet`, `log_event`, `start_task` and `update_task`, which can only change tasks from the same client. Review it again before adding a tool that reads private data or controls anything else.

## Signing

The target uses automatic signing with the project's development team, hardened runtime and one `keychain-access-groups` entitlement. That entitlement needs a provisioning profile, so an ad hoc build cannot read saved approvals. Each developer needs access to the team.

## Client configuration

The [Codex](../.codex/config.toml) and [Claude Code](../.mcp.json) project files run the helper from this Mac's Xcode Debug build. **Integrations → Copy Helper Command** gives the command for the running build. The helper and the app must be signed by the same team. Moving the project folder changes the build path.

- **Codex** reads the file only in a trusted project. It caches the header for a connection, then runs the helper again after a 401 or 403.
- **Claude Code** runs the helper after you trust the project and approve the server. It runs the helper on every connection and again after a 401 or 403. The npm version runs under `node`, so it can only use **Allow Once**. Use the native version for a saved approval.

Both files are per project. An agent reports from every project if the server is added to its user configuration instead, and each agent still needs only one approval, because approvals follow the client, not the project. Do that once the app is installed, since a user-wide entry that points at the Debug build breaks everywhere when the build moves. The reporting rules come with the server, in the instructions it sends when an agent connects.

Never run `--mcp-headers` by hand or paste its output, because it prints a token. `--diagnose-client` is safe and prints the detected launch chain.

## Live checks

Keep OBS off-air. Use `greet` first, since it does not publish. The dated results below come from the [VaporMCP prototype](../Prototypes/VaporMCP/README.md), which the app’s approval code is based on. First approval and milestones have also worked with Claude Code in the app.

| Check | Expected | Result |
| --- | --- | --- |
| Claude Code connects for the first time | Prompt names `com.anthropic.claude-code`, team `Q6L2SF6YDW` | Passed on reconnect, 2026-12-18. The first attempt timed out before the prompt was answered. |
| Codex connects for the first time | Prompt names an OpenAI identifier, team `2DC432GLL2` | Passed, 2026-12-20. The Codex bundled in the ChatGPT app is named `codex`, team `2DC432GLL2`, and was saved with **Always Allow**. |
| **Always Allow**, then open a new client session | Connects with no prompt | Passed with Claude Code, 2026-12-18 |
| Restart the app | Approval remains; client reconnects with a new token | Passed with Claude Code, 2026-12-18 |
| Rebuild the app, then run it | Approval remains | Passed with Claude Code, 2026-12-18 |
| **Deny** | Client fails to connect and nothing is saved | Passed with Claude Code, 2026-12-18 |
| **Allow Once** within 7 seconds, then reconnect | Connects, then prompts again on reconnect | Passed with Claude Code, 2026-12-18 |
| **Allow Once** after the client times out, then reconnect | Connects once with no second prompt | Passed with Claude Code, 2026-12-18 |
| Remove one client while two are connected | Only that client loses access | Pending |
| Claude Code receives the server's instructions | A new session can quote their first sentence without calling a tool | Passed, 2026-12-20. They also arrive when a running session reconnects. |
| Codex receives the server's instructions | A new session can quote their first sentence without calling a tool | Failed, 2026-12-20. Codex lists the tools and can publish, but doesn't show the instructions to its model. |
| Codex receives the reporting rules from the tool descriptions | A new session can quote `start_task`'s milestone and retry rules without calling a tool | Passed, 2026-12-20 |
| Request with no token or a wrong token | HTTP 401 | Passed, 2026-12-18 |
