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
The app owns a runtime coordinator and independently managed services. Launching the app permits configuration and previews. A Start Session action starts or ensures the local server, MCP endpoint, Twitch connection and selected widget windows are running, and begins a new session. Ending a session stops public publication and finalizes history; the app may remain running for configuration. Provide independent service status, start/stop controls, reconnect handling and graceful shutdown. A failed Twitch connection must not disable local widgets or MCP. Starting a session does not itself start an OBS broadcast.

Bind Vapor to loopback on port 8787. Authenticate MCP requests. Keep credentials out of logs and persisted public events.

## Widgets
### Session log
A terminal-inspired chronological feed mixing agent tasks, progress, completion, failures, manual milestones, Twitch follows, subscriptions, gifted subscriptions, raids and cheers. Build and Git events use the same model when integrated. Use monospaced typography, subdued timestamps, source icons and restrained semantic accents. New rows enter at the bottom; older rows leave the visible area. Active tasks can update in place using stable IDs. Community milestones receive brief visual emphasis. Never show raw prompts or tool output automatically.

### Twitch chat
Independent chronological chat widget with usernames, colors, badges, emotes and message text. Support message deletion, moderation synchronization and configurable density. Keep chat separate from agent-facing context.

### Project and community panes
This replaces the single mixed log and the separate chat widget described above: one widget with two independent feeds, so fast-moving chat never pushes project work out of view. They sit side by side, or stacked when the widget is narrow.

- **Project:** a high-level log of what the streamer is working on, from agents, builds, Git and the streamer. Each entry has an emoji for its type of work, matching the Gitmoji used for commits, and a short description. Without a type, it shows its source's icon.
- **Community:** live chat, subs, gifted subs, raids, cheers, and eventually follows and donations. It can be hidden in Settings. Messages show in full, like in Twitch chat, unless Settings limits them to between 1 and 10 lines.

Every event has a category, `project` or `community`, named for what it's about rather than how long it lasts. The app sets it from the event's source. Agents send only a type of work (`feature`, `bug`, `refactor`, `design`, `test`, `docs`, `performance` or `setup`) and a project, so they can't post something that looks like it came from a viewer.

Project entries show the project they're about beside their sender, so viewers can tell repositories apart when several are active. Agents set it to the repository's main folder name, and Git and Xcode entries use the name of the watched folder, so the same project reads the same from every source.

Stretch goals:
- More categories, such as `activity` for small progress updates. Agents would then choose the category, but never a pane, so the layout can change without changing the agents.
- Let the streamer assign categories to panes, and set how long each pane keeps its messages.

Still to decide: where donations come from, since donation monitoring is currently deferred.

### Agent tasks
A task is one row in the project pane from start to finish, instead of a new row for every update.

- Beside its sender, project and start time, the row says **working**, then **done in 12m** or **failed**.
- It keeps its place while the task runs. When the task finishes, the row moves to the bottom, so viewers don't miss the result.
- An agent can only change its own tasks. A task removed in the Dashboard stays removed.
- **working** goes away when the session ends or the agent disconnects. A connection that drops without closing counts as disconnected after 30 minutes, and agents that don't keep one open only stop with the session. If the agent reports on the task again, it picks up where it left off.
- History shows how each task ended, placed at the time it finished.

### Git and Xcode events
The app picks these up itself, by reading files that Git and Xcode already write, so they don't depend on an agent. It checks every 2 seconds, and only commits and builds made during a session are shown.

- **Integrations** lists everything that can post to the project pane: approved agents, then a switch for each service. Git and Xcode start off. Services added later get a switch there too.
- The streamer picks which project folders to watch. A folder covers its repository, that repository's worktrees, and any Xcode project inside them.
- Commit messages are never shown or saved. A commit only shows its branch: "Committed to main". More commits to that branch within 5 minutes share the entry: "3 commits to main". Amended commits, rebases and merges that only move the branch forward aren't counted.
- For builds, only failures and the first success after one are shown, since agents build often: "StreamWidget build failed with 2 errors", then "StreamWidget build fixed". Failing again before it's fixed updates the same entry. File names and error text are never shown. Test runs aren't included.
- Project folder, branch and scheme names do appear on stream.
- Xcode's build list isn't documented by Apple, so an update could break it, and it only has finished builds. Projects that keep their builds outside Xcode's default DerivedData folder aren't found.

### Highlight a message
Clicking a message in either pane grows it out of its row to fill the widget, so viewers can see what's being answered. The text is as large as fits inside an equal margin on every side, and everything behind it dims. It wraps again as it grows, starting from the same line breaks as its row. It always shows the whole message, even with a line limit. Clicking again shrinks it back into its row.

- Its pane holds still while the message is open. New messages still arrive, and its **Jump to Latest** button appears behind the open message once there are rows below the view. A pane that was on its latest message catches up when the message closes.
- A message that's removed, on Twitch or in the Dashboard, leaves the widget at once.
- Dragging still moves the widget, with or without a message open.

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
| `start_task` | Show a task as in progress and return its ID, with an optional type of work |
| `update_task` | Change a task's text, or mark it completed or failed |
| `log_event` | Publish a single development event, with an optional type of work |
| `get_session` | Read public session context |

Identify agents, validate inputs and enforce message length limits. Agents report concise stream-safe summaries, not private conversations, secrets, file contents or raw commands. The server's instructions, sent to each agent when it connects, are the one copy of the reporting rules, and the tool descriptions repeat the milestone, retry and privacy rules from the same text for agents that don't show instructions to their model, such as Codex: a task is a commit-sized piece of work, and after a "no session" error an agent stays silent until it begins its next task. Any agent connected to the server gets them, with nothing to copy into AGENTS.md or each agent's own instructions. They don't guarantee that an agent calls the tools. Investigate lifecycle hooks for reliable start/stop reporting where supported. Do not expose Twitch chat to agents by default. Validate SDK transport compatibility with Vapor and the actual agent clients.

## Twitch integration
Enter a channel name in Settings. The app connects to that channel's public chat while it's open, without a Twitch login, and reconnects by itself when the connection drops. Messages are only shown and saved during a real session.

- **Shown:** chat with name colors, role icons and emotes, plus subs, gifted subs, raids and cheers. A batch of gifted subs is one entry. Twitch's own wording is used for subs, gifts and raids.
- **Animated emotes:** they play in a loop in the widget while their message is in view. Other emotes stay still.
- **Moderation:** messages deleted on Twitch, and messages from people who are timed out or banned, leave the widget. They stay in history, marked as removed.
- **Left out:** during a shared chat, messages from the other channels.
- **Risk:** Twitch's documentation asks for a login to read chat, and doesn't mention connecting without one. If Twitch stops allowing it, chat needs the login below.

The approach follows `/Users/grantdavis/Workspace/Twitch-tvOS`, which reads the same chat connection with a login. Its sample messages are reused as tests.

### Optional login
**Settings → Twitch → Sign in with Twitch** opens Twitch's approval page in the browser. Signing in with the channel's own account adds what Twitch only tells the streamer. The app never sees the password, asks only for read permissions, and keeps the login in the Keychain. The login renews itself. If Twitch stops accepting it, Settings and the Dashboard say so, and chat keeps working.

- **Viewer activity:** follows, channel point rewards, and bits spent on Power-ups. Follows within 30 seconds of each other share one entry. Text typed with a reward isn't shown on its line. A highlighted message stands out in chat instead of getting a line of its own.
- **Channel activity:** hype trains, charity donations, goals reached, and poll and prediction results. Goals that weren't reached, polls without votes and canceled predictions are left out.
- **Pictures:** Twitch's real badges in place of the role icons.

These all show in the community pane and the Dashboard, each type with its own icon and color. Raids, gifted subs, hype trains and highlighted messages also get a tinted background. Each is requested separately, so a channel that can't use one still gets the rest, and Settings lists what Twitch refused.

While streaming, keep the browser hidden during sign-in. The approval page shows a one-time code and the account.

Stretch goals for a later version: ad breaks, shoutouts, goal progress, and votes while a poll or prediction is open.

## Administration and moderation
Live publication is automatic by default; no approval queue or AI moderation. Twitch does the filtering, through AutoMod, blocked terms and bans set up on the channel, so the app has no filters of its own. Reflect Twitch moderation events in the overlay. Optional broadcast delay is off by default. MCP events from authorized agents are published automatically after validation.

The Dashboard lists the live messages, where the streamer can add, edit and remove them, or clear them all. Removing a message there only takes it off the widget, not off Twitch. The application owns the authoritative public feed; OBS only captures it.

### Edit a message
Double-clicking a message in the Dashboard, or choosing **Edit…** from its context menu, changes its text and type of work while the session is running.

- Only project messages can be edited, including those from agents, Git and Xcode. Viewers' messages stay as they wrote them, but can be removed.
- The message changes in place on the widget, without a label saying it was edited. History keeps only the new text.
- Once its text is edited, later updates from its source don't replace it. A task still shows when it's done or failed, and more commits that share an edited entry don't show.

## Search history
A search bar in History finds messages by their text or sender across every saved session, including the running one. Every word has to match; case and accents don't matter. Results are grouped by session, newest first, up to 500 messages, and can be limited to Project or Community. Removed messages are included and marked. Choosing a result opens its session at that message.

## Dock, menu bar and settings
Stream Widget runs as a regular app in the Dock. It opens the Dashboard and the widget at launch, and clicking its Dock icon brings the Dashboard back. Hiding the widget lasts until the next launch or session. The menu bar icon stays as a shortcut to session controls. Hiding the app leaves the widget on screen, so it stays on stream.

Show session state and elapsed time, Vapor/MCP/Twitch connection status, connected agents, Start/End Session, widget open/close and preview controls, Add Log Entry, dashboard, settings and quit. Configure credentials, widget appearance and session behavior. Include a simulator for synthetic chat, agent tasks, community events and build outcomes, with no external side effects.

## Implementation roadmap
1. Discovery: inspect authorized Twitch-tvOS project; verify MCP transport and Twitch permissions.
2. Design and capture spike: Sketch concepts for log/chat/admin; validate native OBS capture before committing to renderer.
3. Foundation: SwiftUI app, runtime coordinator, domain models, event manager and Core Data schema.
4. Native widgets: responsive windows, previews, simulator and animated event rows.
5. Administration: public visibility, clearing, editing and persistence of moderation state.
6. Vapor/MCP: embedded server, authenticated endpoint, agent tools and reporting conventions; test Claude and Codex.
7. Twitch: chat, community events and moderation synchronization from a channel name, then an optional login for events only the streamer can see.
8. Development integrations: manual events first; Git and Xcode build signals where reliable, without delaying core MVP.
9. Integration and polish: lifecycle, reconnects, session history, capture recovery, performance and privacy testing.
10. Installation, once every feature is done: a signed copy in Applications, agent configs that point to it, a Set Up OBS button and setup docs.

## MVP acceptance criteria
- A single macOS app can start a session, expose MCP and connect to Twitch without separate local processes.
- Two independently resizable native widgets can be captured in OBS (or the documented browser fallback if capture validation fails).
- Authorized agents can create, update and complete tasks; Twitch community events appear in the same chronological log.
- Chat appears independently and automatically; the streamer can remove and clear messages without refreshing or restarting.
- Removed entries do not reappear; Twitch deletions are reflected.
- Session history survives restart, credentials are protected, and simulated events enable testing without going live.
- Service failures are visible and recoverable without bringing down unrelated services.

## Deferred work
Independent PayPal donation monitoring (investigate payment flow, API eligibility and notification latency); no donation client or connection status in MVP. Advanced alerts, session recaps, VOD chapter markers, multi-agent visualizations, sophisticated spam analysis, browser renderer unless required, and automatic OBS broadcast detection are future enhancements.

### More search filters

Let history search filter by sender and type of work, which are already saved with each message.

### App icon

Design an icon for Stream Widget. The Dock shows macOS's generic app icon until then.

## Open questions
Native OBS capture behavior; Swift MCP/Vapor transport integration; target macOS version and final widget visual design. No local repository files have been inspected or modified as part of drafting this specification.
