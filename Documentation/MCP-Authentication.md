# Stream Widget MCP authentication

**Status: built into the Stream Widget app, live testing in progress.** The approval flow works with Claude Code, and saved approvals survive a restart and a rebuild. Codex connects with a saved approval and publishes, but doesn't show the server's instructions to its model. See the [checklist](#live-checks).

**Goal.** Codex and Claude Code connect without copied tokens or environment variables. Each new client needs one approval from the person at the Mac, and any client can be revoked on its own.

## How it works

```text
Agent ── starts ──▶ StreamWidget --mcp-stdio ── runs ──▶ StreamWidget --mcp-headers ── Unix socket ──▶ Stream Widget
                        │        ▲                                                                        │
                        │        │                              identify caller, check or ask for approval │
                        │        └───────────────────── {"Authorization":"Bearer …"} ◀────────────────────┘
                        │
                        └── authenticated Streamable HTTP ──▶ http://127.0.0.1:8787/mcp
```

1. The agent starts the app's own executable with `--mcp-stdio`, like any command-based MCP server. This bridge opens no window. It relays messages between the agent and the running app.
2. The bridge runs the same executable with `--mcp-headers` to get a token. This helper never reads the Keychain. It's a separate process because macOS can't verify a running process whose executable has been replaced, such as by a rebuild.
3. The helper connects to a socket in the user's private temporary directory. The app confirms that the peer has the same user and code signature.
4. The app walks up the helper's parent processes, skips the bridge and shells, and takes the first remaining process as the client. It reads the client's code signature from macOS. An app that runs agents, such as T3 Code, isn't the client: the agent it starts is.
5. A remembered client gets a token at once. Otherwise the app shows a prompt with the client's path, signing identifier, team and launch chain.
6. The server checks the token on every request. If the app restarts, the bridge gets a new token and starts a new session without involving the agent.

An agent that supports a headers helper can skip the bridge: it connects to the URL itself and runs `--mcp-headers` for the token.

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

The client has about 7 seconds to receive an answer, because Claude Code and Codex stop a headers helper after 10. The prompt stays up for 90 seconds in total. An alert appears when the client stops waiting, and another after a late approval says to reconnect. After a timeout, **Always Allow** still saves the approval, and **Allow Once** applies to that client's next connection within 2 minutes. Either way, the client must reconnect. Claude Code may report the timeout as `Dynamic Client Registration rejected (HTTP 404)`, because it tries OAuth after the 401.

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

**Integrations → Set up agents** sets up each agent with the running copy of the app. **Preview** shows the changes first, and files are backed up to `~/Library/Application Support/Stream Widget/Backups` before they're edited.

- **Claude Code:** adds a plugin in `~/.claude/skills/stream-widget` with the server and the live session reminder. It also removes the `stream_widget` entry that `claude mcp add` put in `~/.claude.json`, because Claude would connect to both. The npm version can run under `node`, so it can only use **Allow Once**. Use the native version for a saved approval.
- **Codex:** adds the server and the reminder hook to `~/.codex/config.toml`. Codex only runs the hook once it's trusted with `/hooks`.
- **T3 Code:** works through the Claude Code and Codex it runs. Its own entry can take the place of theirs, so don't add the server there.
- **Other apps:** **Set it up yourself** has the command and its argument.

Each agent has the server in its user configuration, so it can report from every project, and still needs only one approval, because approvals follow the client, not the project. The repository has no project configuration for the server.

### Debug and release builds

An entry names one copy's executable. The page says which copy each agent is set up with, and **Use This Copy** switches it to the one that's running. Opening a copy never switches an agent by itself. Both copies use the same port, so only one can accept agents at a time. The executable and the app must be signed by the same team.

### Custom Claude folders

Claude Code can keep separate profiles in folders set with `CLAUDE_CONFIG_DIR`. The app can't read that variable, so it looks in the home folder for names that start with `.claude-` and have a `.claude.json` inside, which Claude adds the first time it uses one. Each has its own row, such as **Claude Code (personal)** for `~/.claude-personal`, so a profile only reports to the stream if you set it up. Approvals are shared, because every profile runs the same client, and they're revoked when the last profile is removed.

For a folder anywhere else, set up Claude Code, then link the plugin to it:

```sh
mkdir -p "$CLAUDE_CONFIG_DIR/skills"
ln -s ~/.claude/skills/stream-widget "$CLAUDE_CONFIG_DIR/skills/stream-widget"
```

### Connecting by URL

Entries that use the server's URL with `--mcp-headers` still work: `headersHelper` in Claude Code, and `http_headers_helper` in Codex. Both run the helper again after a 401 or 403.

The reporting rules come with the server, in the instructions it sends when an agent connects.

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
| Claude Code connects through `--mcp-stdio` | Connects with no prompt once approved, and the app sees Claude Code and the app it runs in | Passed from T3 Code with an isolated test build, 2026-12-26 |
| Restart the app and replace its executable while a bridge is running | The agent's next request works | Passed with an isolated test build, 2026-12-26 |
| Codex connects through `--mcp-stdio` | Connects with no prompt once approved | Pending |
| A new T3 Code thread connects through T3 Code's own entry | Lists the server's tools | Passed with Claude Code, 2026-12-26 |
