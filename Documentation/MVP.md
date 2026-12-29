# Stream Widget — MVP specification

## Purpose
A self-contained macOS companion for software development streams. Combine agent progress, development milestones and Twitch community events into a terminal-style session log. Minimize operational overhead while streaming.

## Scope and decisions
- SwiftUI application shell, with AppKit for widget window management.
- Embedded Vapor server hosting the official Swift MCP SDK (1.0 or compatible release).
- Core Data for session history and event persistence; Keychain for credentials.
- A native SwiftUI widget window captured in OBS.
- Direct Twitch integration; no StreamElements, Streamlabs or other streaming middleware.
- Donations are out of scope. PayPal donations are planned in `TODO.md`.

## Runtime and lifecycle
The app owns a runtime coordinator and independently managed services. Launching the app begins a session, and after one ends a Start Session action begins the next. Starting a session starts or ensures the local server, MCP endpoint, Twitch connection and selected widget windows are running. Ending a session stops public publication and finalizes history; the app may remain running for configuration. Provide independent service status, start/stop controls, reconnect handling and graceful shutdown. A failed Twitch connection must not disable local widgets or MCP. Starting a session does not itself start an OBS broadcast.

Bind Vapor to loopback on port 8787. Authenticate MCP requests. Keep credentials out of logs and persisted public events.

## Widgets
### Session log
One terminal-style widget with two independent feeds, project and community, so fast-moving chat never pushes project work out of view. They sit side by side, or stacked when the widget is narrow for its text size, which the Widget page changes from 10 to 24 points. Rows use monospaced type unless the Widget page picks another font, subdued timestamps, source icons and restrained accents. New rows enter at the bottom and older ones scroll away or fade out. Community milestones get brief emphasis. Raw prompts and tool output are never shown.

- **Project:** a high-level log of what the streamer is working on, from agents, builds, Git and the streamer. Each entry has an emoji for its type of work, matching the Gitmoji used for commits, and a short description. Without a type, it shows its source's icon.
- **Community:** Twitch chat and events. It can be hidden on the Widget page. Messages show in full, like in Twitch chat, unless the Widget page limits them to between 1 and 10 lines.

Rows fade out after a time set separately for each pane on the Widget page: 30 seconds, 1, 2, 5 or 10 minutes, or never. It starts at 2 minutes.

- A row's time counts from when it arrived or finished, and starts again when its text or status changes. A working task stays until it finishes.
- Scrolling a pane brings all of its rows back with their full time. While it's scrolled back, nothing fades.
- A highlighted message gets its full time again when it closes.
- Fading only hides a row from the widget. A faded row can't be clicked, and it stays in the Dashboard and History.

Every event has a category, `project` or `community`, named for what it's about rather than how long it lasts. The app sets it from the event's source. Agents send only a type of work (`feature`, `bug`, `refactor`, `design`, `test`, `docs`, `performance` or `setup`) and a project, so they can't post something that looks like it came from a viewer.

Project entries show the project they're about beside their sender, so viewers can tell repositories apart when several are active. Agents set it to the repository's main folder name, and Git and Xcode entries use the name of the watched folder, so the same project reads the same from every source.

### Agent tasks
A task is one row in the project pane from start to finish, instead of a new row for every update.

- Beside its sender, project and start time, the row says **working**, then **done in 12m** or **failed**.
- It keeps its place while the task runs. When the task finishes, the row moves to the bottom, so viewers don't miss the result.
- An agent can only change its own tasks. A task removed in the Dashboard stays removed.
- **working** goes away when the session ends or the agent disconnects. A connection that drops without closing counts as disconnected after 30 minutes, and agents that don't keep one open only stop with the session. If the agent reports on the task again, it picks up where it left off.
- History shows how each task ended, placed at the time it finished.

### Git and Xcode events
The app picks these up itself, by reading files that Git and Xcode already write, so they don't depend on an agent. It checks every 2 seconds, and only commits and builds made during a session are shown.

- **Integrations** lists everything that can post to the widget: Twitch, approved agents, a switch for each service, then the watched projects. Git and Xcode start off. Services added later get a switch there too.
- The streamer picks which project folders to watch. A folder covers its repository, that repository's worktrees, and any Xcode project inside them.
- A folder that only holds repositories is scanned once, after the streamer approves the number found, and again only with **Refresh**. New repositories are never watched without approval.
  - Each repository can be switched off, and posts under its own folder name. Branch names are hidden unless switched on.
  - The scan goes three levels deep and skips hidden folders, `node_modules`, symlinks and worktree folders. It refuses the home folder and anything above it, more than 200 repositories, or more than 5,000 folders.
- Commit messages are never shown or saved. A commit only shows its branch: "Committed to main". More commits to that branch within 5 minutes share the entry: "3 commits to main". Amended commits, rebases and merges that only move the branch forward aren't counted.
- For builds, only failures and the first success after one are shown, since agents build often: "StreamWidget build failed with 2 errors", then "StreamWidget build fixed". Failing again before it's fixed updates the same entry. File names and error text are never shown. Test runs aren't included.
- Project folder, branch and scheme names do appear on stream.
- Xcode's build list isn't documented by Apple, so an update could break it, and it only has finished builds. Projects that keep their builds outside Xcode's default DerivedData folder aren't found.

### Highlight a message
Clicking a message in either pane grows it out of its row to fill the widget, so viewers can see what's being answered. The text is as large as fits inside an equal margin on every side, and everything behind it dims. It's laid out once at its final size and starts scaled down over its row, with text the same size, so its lines never wrap again. The two cross-fade as it grows. It always shows the whole message, even with a line limit. Clicking again shrinks it back into its row.

- Its pane holds still while the message is open. New messages still arrive, and its **Jump to Latest** button appears behind the open message once there are rows below the view. A pane that was on its latest message catches up when the message closes.
- A message that's removed, on Twitch or in the Dashboard, leaves the widget at once.
- Dragging still moves the widget, with or without a message open.

### Window behavior
The widget has a stable capture title, borderless presentation, resizing, remembered dimensions and position, configurable background and a choice of normal, always-on-top or always-on-bottom position. On the bottom it stays under other windows, shows on every Space and is still captured by OBS. Use adaptive SwiftUI layouts to vary visible row count, typography and metadata based on available space. Share rendering components with native previews.

## Event architecture
```text
Agents → MCP / Vapor ─┐
Twitch client ────────┼→ Event manager → public feed → SwiftUI widgets → OBS
Manual controls ──────┤        │
Git / Xcode ──────────┘        ├→ Core Data history
                              └→ private admin interface
```
Use Swift actors for shared runtime state and asynchronous event distribution. Maintain separate domain and Core Data models. Each event has a stable ID, session ID, timestamp, source, kind, public message, status, optional metadata and visibility state. Support insertion, update, removal from public display and clearing a feed. Persist visibility so hidden events cannot reappear after reopening a widget. Clearing a widget does not erase session history. Keep the project and community feeds separate. Deduplicate external events and handle reconnects.

## MCP integration
Expose a local authenticated MCP endpoint (proposed `/mcp`) to Codex, Claude Code and other compatible agents. Suggested tools:

| Tool | Purpose |
|---|---|
| `start_task` | Show a task as in progress and return its ID, with an optional type of work |
| `update_task` | Change a task's text, or mark it completed or failed |
| `log_event` | Publish a single development event, with an optional type of work |
| `needs_attention` | Tell the streamer privately, with a silent notification, that the agent is blocked on them |

Identify agents, validate inputs and enforce message length limits. Agents report concise stream-safe summaries, not private conversations, secrets, file contents or raw commands. The server's instructions, sent to each agent when it connects, are the one copy of the reporting rules, and the tool descriptions repeat the milestone, retry and privacy rules from the same text for agents that don't show instructions to their model, such as Codex: a task is a commit-sized piece of work, and after a "no session" error an agent stays silent until it begins its next task. Any agent connected to the server gets them, with nothing to copy into AGENTS.md or each agent's own instructions. They don't guarantee that an agent calls the tools: an agent that loads tools on demand can skip `start_task` at the start of a new task. So the rules say to call it in the first batch of tool calls, before research or planning.

### Notifications
The app posts a silent macOS banner, with no sound, when an agent needs the streamer, so they know when to shift their attention. Only two things notify: an agent calling `needs_attention`, and a task ending as `failed`. Starts, log entries and completed tasks never do, because the streamer asked for them.

- A banner reads "claude needs you" or "claude task failed", with the project beneath and the agent's message as its body. Banners group by project, and a repeated failure for the same task replaces its banner.
- Clicking a banner brings the agent's app forward if it's already running, and does nothing otherwise. The app is the nearest one with a Dock icon above the client's process, found each time the client asks for access, so the agent's own app, such as Codex, or the terminal it runs in. Its icon appears on the banner. Windows and tabs aren't targeted.
- `needs_attention` is never published to the widget or saved to history, and works without a live session. Banners appear on the main display, so they show on stream if it's captured. The tool's rules ask agents for one generic sentence, with no secrets, paths, code or commands.
- Settings has one switch, on by default. The Simulator has its own switch, off by default and never saved, that lets its failing task and an "Agent needs attention" sample post banners.
- Authorization is requested at launch when the switch is on, and again when it's turned on. If macOS denies it, nothing is posted.

While a session is live, the app also writes a one-line reminder to `~/Library/Application Support/Stream Widget/live-session-reminder.txt`, and deletes it when the session ends. A `UserPromptSubmit` hook in the streamer's Claude Code user settings prints that file, so each message carries the reminder while live and nothing otherwise. The reminder's text comes from the same rules.

Hooks only remind. They don't publish rows: they see turns, not commit-sized tasks, and can only signal working or done, since a stream-safe summary can't be taken from prompts or tool output. A hook-driven row would also duplicate or conflict with the agent's own task rows. Codex has its own hook system, not yet set up.

Agents can only publish. No tool lets an agent read the session, chat or other agents' messages.

## Twitch integration
Enter a channel name on the Integrations page. The app connects to that channel's public chat while it's open, without a Twitch login, and reconnects by itself when the connection drops. Messages are only shown and saved during a real session.

- **Shown:** chat with name colors, role icons and emotes, plus subs, gifted subs, raids and cheers. A batch of gifted subs is one entry. Twitch's own wording is used for subs, gifts and raids.
- **Animated emotes:** they play in a loop in the widget while their message is in view. Other emotes stay still.
- **Moderation:** messages deleted on Twitch, and messages from people who are timed out or banned, leave the widget. They stay in history, marked as removed.
- **Left out:** during a shared chat, messages from the other channels.
- **Risk:** Twitch's documentation asks for a login to read chat, and doesn't mention connecting without one. If Twitch stops allowing it, chat needs the login below.

The approach follows `/Users/grantdavis/Workspace/Twitch-tvOS`, which reads the same chat connection with a login. Its sample messages are reused as tests.

### Optional login
**Integrations → Twitch → Sign in with Twitch** opens Twitch's approval page in the browser. Signing in with the channel's own account adds what Twitch only tells the streamer. The app never sees the password, asks only for read permissions, and keeps the login in the Keychain. The login renews itself. If Twitch stops accepting it, Integrations and the Dashboard say so, and chat keeps working.

- **Viewer activity:** follows, channel point rewards, and bits spent on Power-ups. Follows within 30 seconds of each other share one entry. Text typed with a reward isn't shown on its line. A highlighted message stands out in chat instead of getting a line of its own.
- **Channel activity:** hype trains, charity donations, goals reached, and poll and prediction results. Goals that weren't reached, polls without votes and canceled predictions are left out.
- **Pictures:** Twitch's real badges in place of the role icons.

These all show in the community pane and the Dashboard, each type with its own icon and color. Raids, gifted subs, hype trains and highlighted messages also get a tinted background. Each is requested separately, so a channel that can't use one still gets the rest, and Integrations lists what Twitch refused.

While streaming, keep the browser hidden during sign-in. The approval page shows a one-time code and the account.

## Administration and moderation
Live publication is automatic by default; no approval queue or AI moderation. Twitch does the filtering, through AutoMod, blocked terms and bans set up on the channel, so the app has no filters of its own. Reflect Twitch moderation events in the overlay. MCP events from authorized agents are published automatically after validation.

The Dashboard lists the live messages, where the streamer can add, edit and remove them, or clear them all. Removing a message there only takes it off the widget, not off Twitch. The application owns the authoritative public feed; OBS only captures it.

### Edit a message
Double-clicking a message in the Dashboard, or choosing **Edit…** from its context menu, changes its text and type of work while the session is running.

- Only project messages can be edited, including those from agents, Git and Xcode. Viewers' messages stay as they wrote them, but can be removed.
- The message changes in place on the widget, without a label saying it was edited. History keeps only the new text.
- Once its text is edited, later updates from its source don't replace it. A task still shows when it's done or failed, and more commits that share an edited entry don't show.

## Search history
A search bar in History finds messages by their text or sender across every saved session, including the running one. Every word has to match; case and accents don't matter. Results are grouped by session, newest first, up to 500 messages, and can be limited to Project or Community. Removed messages are included and marked. Choosing a result opens its session at that message.

## Dock, menu bar and settings
Stream Widget runs as a regular app in the Dock. It starts a session and opens the Dashboard and the widget at launch, and clicking its Dock icon brings the Dashboard back. Hiding the widget lasts until the next launch or session. Hiding the app leaves the widget on screen, so it stays on stream. Settings can have macOS open the app at login, which is off by default.

The menu bar icon is a short menu: Show Dashboard, Show or Hide Widget, Start or End Session, and Quit. Everything else is in the main window, whose toolbar has a Show or Hide Widget toggle on every page: the Dashboard shows session state and elapsed time and server and Twitch status, and adds log entries; Widget configures the widget's window, messages and text; Integrations connects Twitch, agents, Git and Xcode; Settings configures startup, notifications and history. Include a simulator for synthetic chat, agent tasks, community events and build outcomes, with no external side effects.

## Implementation roadmap
Steps 1 to 9 are done.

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
- The native widget can be captured in OBS and resized.
- Authorized agents can create, update and complete tasks in the project pane; Twitch chat and events appear in the community pane.
- Chat appears automatically; the streamer can remove and clear messages without refreshing or restarting.
- Removed entries do not reappear; Twitch deletions are reflected.
- Session history survives restart, credentials are protected, and simulated events enable testing without going live.
- Service failures are visible and recoverable without bringing down unrelated services.

## After the MVP
Features planned after the MVP are listed in `TODO.md`.
