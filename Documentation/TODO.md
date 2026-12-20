# To-Do

Features to build next, roughly in the order they were asked for. Each needs
a plan and approval before work starts.

## YouTube chat and events

Show YouTube Live chat and events in the community pane beside Twitch.

- **Chat:** messages with the owner, moderator, member and verified roles.
  Emoji show as their text code, since the API doesn't send images.
- **Super Chats and Super Stickers:** their own event type, with the amount
  as YouTube shows it and the viewer's comment.
- **Memberships:** new members, milestones and gifted memberships, shown like
  Twitch subs and gifted subs but in YouTube's wording.
- **Gifts (Jewels):** their own event type.
- **Polls:** the result when a poll ends.
- **Moderation:** a deleted message or a banned viewer removes their
  messages from the widget, as Twitch does.
- **Subscribers:** shown like follows. Only public subscriptions are visible,
  and they have to be checked about once a minute.
- **Source mark:** a small YouTube or Twitch mark on each community message.

Approach:

- Official YouTube Data API only.
- Sign in with Google from a "Personal" Google Cloud project, read-only,
  kept in the Keychain. Setup happens off stream.
- Read chat only during live sessions, because the daily quota covers about
  5 hours of chat. Try HTTP streaming first and fall back to polling.
- A `StreamYouTube` package target alongside `StreamTwitch`, a Settings
  section, a Dashboard status row, Simulator samples and tests.
- Test on an unlisted stream.

## Pinned highlights

A persistent banner in the widget header, between "SESSION LOG" and the live
status, that celebrates the session's top supporters.

- **Pinned automatically** from the session's events, for example:
  - biggest donation (cheers, Super Chats, charity, and PayPal once it exists)
  - biggest gifter (gifted subs and memberships)
  - top or newest subscriber
- **Rotates** when there's more than one highlight, either by fading
  between them or as a scrolling marquee.
- Updates in place when someone takes the top spot.

To decide when planning:

- Whether highlights reset each session or each day.
- What "top subscriber" means: longest streak, highest tier or most recent.
- How to compare amounts across bits, currencies and platforms.
- Whether pins can also be set or cleared by hand from the Dashboard.
- How the banner fits when the widget is narrow.

## PayPal donations

Show donations made through PayPal in the community pane, as their own
event type.

Research first:

- How services like StreamElements and Streamlabs collect donations. They
  host their own tip page that viewers go to, and get notified when a
  payment completes.
- Whether this needs a hosted donation page or website of our own, since
  PayPal sends payment notifications to a public URL and the app only
  listens on this Mac.
- PayPal's API eligibility, fees and how quickly notifications arrive.

## More categories and pane assignment

- More categories, such as `activity` for small progress updates. Agents
  would then choose the category, but never a pane, so the layout can change
  without changing the agents.
- Let the streamer assign categories to panes, and set how long each pane
  keeps its messages.

## More Twitch events

Ad breaks, shoutouts, goal progress, and votes while a poll or prediction is
open.

## App icon

Design an icon for Stream Widget. The Dock shows macOS's generic app icon
until then.

## More search filters

**Low priority.** Let history search filter by sender and type of work, which
are already saved with each message.

## Other ideas

Advanced alerts, session recaps, VOD chapter markers, multi-agent
visualizations, spam analysis and detecting when OBS starts broadcasting.
