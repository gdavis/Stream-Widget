# Stream Widget — MVP specification

## Purpose
A self-contained macOS companion for software development streams. Combine agent progress, development milestones and Twitch community events into a chronological terminal-style session log, with a separate Twitch chat widget. Minimize operational overhead while streaming.

## Scope and decisions
- SwiftUI application shell, with AppKit for widget window management.
- Embedded Vapor server hosting the official Swift MCP SDK (1.0 or compatible release).
- Core Data for session history and event persistence; Keychain for credentials.
- Native SwiftUI widget windows captured independently in OBS. Browser rendering is a fallback, not an MVP deliverable.
- Direct Twitch integration; no StreamElements, Streamlabs or other streaming middleware.
- Donations are deferred; reserve a donation event type for future independent PayPal integration.

## Runtime and lifecycle
A menu bar application owns a runtime coordinator and independently managed services. Launching the app permits configuration and previews. A Start Session action starts or ensures the local server, MCP endpoint, Twitch connection and selected widget windows are running, and begins a new session. Ending a session stops public publication and finalizes history; the app may remain running for configuration. Provide independent service status, start/stop controls, reconnect handling and graceful shutdown. A failed Twitch connection must not disable local widgets or MCP. Starting a session does not itself start an OBS broadcast.

Bind Vapor to loopback by default, with a configurable port (proposed 8787). Authenticate MCP requests. Keep credentials out of logs and persisted public events.

## Widgets
### Session log
A terminal-inspired chronological feed mixing agent tasks, progress, completion, failures, manual milestones, Twitch follows, subscriptions, gifted subscriptions, raids and cheers. Build and Git events use the same model when integrated. Use monospaced typography, subdued timestamps, source icons and restrained semantic accents. New rows enter at the bottom; older rows leave the visible area. Active tasks can update in place using stable IDs. Community milestones receive brief visual emphasis. Never show raw prompts or tool output automatically.

### Twitch chat
Independent chronological chat widget with usernames, colors, badges, emotes and message text. Support message deletion, moderation synchronization and configurable density. Keep chat separate from agent-facing context.

### Planned: project and Twitch panes
Not built yet. This replaces the single mixed log and the separate chat widget described above: one widget with two independent feeds, so fast-moving chat never pushes project work out of view.

- **Project pane (left column):** a high-level log of what the streamer is working on. Each entry has an icon for its type of work, following the Gitmoji scheme used for commits, and a short description. Starting a bug conversation with an agent adds a bug entry describing the bug; starting a feature adds a feature entry naming it. Entries are persistent and stay visible much longer than Twitch activity.
- **Twitch pane:** live chat, follows, subscriptions, donations and other Twitch events. It moves quickly, and older entries scroll away.

Every event has a category, and the app decides which pane shows each category:

- **System:** lasting project messages, shown in the project pane.
- **Ephemeral:** short-lived activity such as chat and Twitch events, shown in the Twitch pane.

Agents choose the category when they publish through MCP, along with the type of work. They name a category, never a pane, so the layout can change without changing the agents. Build the split before or together with the Twitch integration.

Stretch goal: add more panes and categories, and let the streamer assign categories to panes.

Still to decide:
- Final category names, and which one applies when an agent doesn't choose.
- Which types of work to include, and their icons.
- Where the source icons and colors (me, Claude, Codex) go once the icon shows the type of work.
- Whether build and Git events belong in the project pane.
- Where donations come from, since donation monitoring is currently deferred.

### Window behavior
Each widget has a stable capture title, borderless presentation, independent resizing, remembered dimensions and position, configurable background and optional always-on-top behavior. Use adaptive SwiftUI layouts to vary visible row count, typography and metadata based on available space. Share rendering components with native previews. Explore designs using Sketch MCP once configured.

### Capture validation gate
Before investing in widget polish, test OBS window capture for transparency, occlusion, Spaces, minimization, Retina sharpness, resizing, animation performance and capture recovery after restart. If native capture is unsuitable, retain the event architecture and add a Vapor-served browser renderer with responsive CSS and SSE as a fallback.

## Event architecture
```text
Agents → MCP / Vapor ─┐
Twitch client ────────┼→ Event manager → public feed → SwiftUI widgets → OBS
Manual controls ──────┤        │
Git / Xcode ──────────┘        ├→ Core Data history
                              └→ private admin interface
```
Use Swift actors for shared runtime state and asynchronous event distribution. Maintain separate domain and Core Data models. Each event has a stable ID, session ID, timestamp, source, kind, public message, status, optional metadata and visibility state. Support insertion, update, removal from public display and clearing a feed. Persist visibility so hidden events cannot reappear after reopening a widget. Clearing a widget does not erase session history. Keep chat and log as separate public feeds. Deduplicate external events and handle reconnects.

## MCP integration
Expose a local authenticated MCP endpoint (proposed `/mcp`) to Codex, Claude Code and other compatible agents. Suggested tools:

| Tool | Purpose |
|---|---|
| `start_task` | Create a task and return its stable ID |
| `update_task` | Update progress or publish a meaningful milestone |
| `complete_task` | Report completion |
| `fail_task` | Report failure or blocker |
| `log_event` | Publish a concise development event |
| `get_session` | Read public session context |

Identify agents, validate inputs and enforce message length limits. Agents report concise stream-safe summaries, not private conversations, secrets, file contents or raw commands. Configure reporting conventions in AGENTS.md and CLAUDE.md; MCP alone does not guarantee tool invocation. Investigate lifecycle hooks for reliable start/stop reporting where supported. Do not expose Twitch chat to agents by default. Validate SDK transport compatibility with Vapor and the actual agent clients.

## Twitch integration
Reference project: `/Users/grantdavis/Workspace/Twitch-tvOS`. Review only this project when authorized; identify reusable Swift networking and parsing code and extract or modernize it as appropriate. Its contents have not yet been inspected.

Authenticate directly with Twitch using appropriate OAuth scopes. Receive chat, follows, subscriptions, gifts, raids, cheers and moderation events. Investigate EventSub WebSocket and the existing chat transport before choosing the implementation. Handle token refresh, reconnects, deduplication, badges and emotes. Route chat to its own widget and community events to the log. Support Twitch-side deletion, timeout and ban actions with appropriate permissions.

## Administration and moderation
Live publication is automatic by default; no approval queue or AI moderation. Leverage Twitch AutoMod. Provide simple case-insensitive blocked keywords/phrases, blocked users and basic duplicate/flood protection. Reflect Twitch moderation events in the overlay. Optional broadcast delay is off by default. MCP events from authorized agents are published automatically after validation.

The native admin window provides live log and chat views, individual removal, log editing, manual log entries, clear each widget independently, pause/hide each widget, and source/user visibility controls. Distinguish overlay-only removal from Twitch-side moderation. Provide emergency Hide Chat in the menu bar. The application owns the authoritative public feed; OBS only captures it.

## Menu bar and settings
Show session state and elapsed time, Vapor/MCP/Twitch connection status, connected agents, Start/End Session, widget open/close and preview controls, pause/hide public feeds, Add Log Entry, dashboard, settings and quit. Configure port, credentials, widget appearance, blocked terms/users and session behavior. Include a simulator for synthetic chat, agent tasks, community events and build outcomes, with no external side effects.

## Implementation roadmap
1. Discovery: inspect authorized Twitch-tvOS project; verify MCP transport and Twitch permissions.
2. Design and capture spike: Sketch concepts for log/chat/admin; validate native OBS capture before committing to renderer.
3. Foundation: SwiftUI menu bar app, runtime coordinator, domain models, event manager and Core Data schema.
4. Native widgets: responsive windows, previews, simulator and animated event rows.
5. Administration: public visibility, clearing, editing, filtering, emergency hide and persistence of moderation state.
6. Vapor/MCP: embedded server, authenticated endpoint, agent tools and reporting conventions; test Claude and Codex.
7. Twitch: reuse client code where practical, OAuth, chat, community events and moderation synchronization.
8. Development integrations: manual events first; Git and Xcode build signals where reliable, without delaying core MVP.
9. Integration and polish: lifecycle, reconnects, session history, capture recovery, performance and privacy testing.

## MVP acceptance criteria
- A single macOS app can start a session, expose MCP and connect to Twitch without separate local processes.
- Two independently resizable native widgets can be captured in OBS (or the documented browser fallback if capture validation fails).
- Authorized agents can create, update and complete tasks; Twitch community events appear in the same chronological log.
- Chat appears independently and automatically; admin can remove, clear, pause and hide feeds without refreshing or restarting.
- Blocked content is suppressed; removed entries do not reappear; Twitch deletions are reflected.
- Session history survives restart, credentials are protected, and simulated events enable testing without going live.
- Service failures are visible and recoverable without bringing down unrelated services.

## Deferred work
Independent PayPal donation monitoring (investigate payment flow, API eligibility and notification latency); no donation client or connection status in MVP. Advanced alerts, session recaps, VOD chapter markers, multi-agent visualizations, sophisticated spam analysis, browser renderer unless required, and automatic OBS broadcast detection are future enhancements.

### Highlight a message in the widget

Let the streamer click a message row in the widget to highlight it, so viewers can see which event, chatter or question is being answered.

- Clicking a row highlights it. Clicking the highlighted row again clears the highlight.
- **Jump to Latest** also clears the highlight.
- Applies to session log rows and, once it exists, the chat widget.
- Clicking inside the widget currently starts a window drag, so the widget must tell a click from a drag.

## Open questions
Native OBS capture behavior; reusable Twitch-tvOS components; exact Twitch authorization scopes; Swift MCP/Vapor transport integration; target macOS version and final widget visual design. No local repository files have been inspected or modified as part of drafting this specification.
