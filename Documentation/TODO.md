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
- A `StreamYouTube` package target alongside `StreamTwitch`, an
  Integrations section, a Dashboard status row, Simulator samples and tests.
- Test on an unlisted stream.

## Dynamic backdrop

The widget shows one still image behind the streamer, picked in Settings.
Make it change during a stream.

- **Image library:** keep several backdrops and switch between them.
- **Promos:** show a promo on the backdrop for a short time, then bring the
  image back.
- **Twitch redeems:** viewers spend channel points to change the backdrop.
  These show in the project pane, not the community pane, to say why the
  backdrop changed and who did it.

## Pinned highlights

Highlights that celebrate the session's best moments. Each place has its own,
and they don't replace each other.

- **Capsule, top supporter:** a label at the top of the message panel that thanks the session's top
  gifter or donator, or the latest sub when there are neither.
  - Each event is worth money so they can be compared: a bit is one cent, a
    sub is $6, and a charity donation is its amount.
  - Ranked from the session's visible events. Hiding an event takes it out.
  - Promos from the Promos tab take its place on a timer, one line at a time.
    The capsule resizes to fit each line, then the supporter returns.
- **Project pane:** a pinned project highlight, such as the biggest task or
  the latest milestone.
- **Community pane:** a pinned message highlight, such as a viewer's
  highlighted message or one the streamer picked.
- Each pane's pin sits at the top of its own pane and updates in place when
  something takes its spot.

To decide when planning the pane highlights:

- What gets pinned in each pane, and whether it's picked automatically.
- Whether pins can also be set or cleared by hand from the Dashboard.
- Whether a pane rotates between several highlights, by fading or as a
  scrolling marquee.
- How the pin shares space with the feed in a short pane.
- How to value subs at other tiers, Prime and Super Chats, and amounts in
  other currencies.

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

## RevenueCat purchases

Celebrate new Mimir subscribers and one-time purchases in the community pane.
See [the feature idea](RevenueCat-Purchases.md).

## More categories and pane assignment

- More categories, such as `activity` for small progress updates. Agents
  would then choose the category, but never a pane, so the layout can change
  without changing the agents.
- Let the streamer assign categories to panes.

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
