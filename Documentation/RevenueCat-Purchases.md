# RevenueCat purchase events

**Status: idea, not started.** Researched on December 27, 2026. Nothing has been built or tested, and the plan still needs approval before work starts.

**Goal.** When someone subscribes to Mimir or buys it outright during a stream, show it as a highlighted row with confetti, like a Twitch sub.

## How it would work

```text
Purchase ──▶ RevenueCat ── signed webhook ──▶ Tailscale Funnel ──▶ Stream Widget's webhook listener ──▶ community pane
                                              public HTTPS         127.0.0.1, its own port
```

- **RevenueCat webhooks:** RevenueCat posts each purchase to a public HTTPS address, usually within 5 to 60 seconds.
- **Tailscale Funnel:** gives the Mac that runs the widget that public address. It has to be Funnel and not Serve, because RevenueCat isn't on the tailnet. Started with `--bg`, it resumes after a restart.
- **Listener:** a small HTTP listener in the app, on a different port from the agents' MCP server on 8787. Funnel must never point at the MCP port.

## What shows

| RevenueCat event | Row |
| --- | --- |
| `INITIAL_PURCHASE`, paid | “New Mimir yearly subscriber!” |
| `RENEWAL` with `is_trial_conversion` | Same as a new subscriber |
| `NON_RENEWING_PURCHASE`, paid | “Someone just bought Mimir Pro for Mac!” |
| `INITIAL_PURCHASE` with `period_type` `TRIAL` | Nothing |
| Other renewals, cancellations, refunds and `SANDBOX` events | Nothing |

- **Free Mac trial:** `MIMIR_MACOS_FREETRIAL` is a $0 one-time purchase, so it arrives as `NON_RENEWING_PURCHASE`. Skip anything without a price above zero.
- **Privacy:** buyers have no name to show. Never show or save prices, countries, customer IDs or customer attributes.

Products in Mimir's StoreKit configuration: `MIMIR_IOS_PRO`, `MIMIR_MACOS_PRO`, `MIMIR_MACOS_MONTHLY` and `MIMIR_MACOS_YEARLY`.

## What to build

1. **Funnel test:** confirm that a request from the internet reaches a local test page, before building anything else.
2. **Package target:** a `StreamRevenueCat` target alongside `StreamTwitch`, which checks, decodes and publishes events. Vapor is already a dependency through LocalMCP.
3. **Signature check:** turn on HMAC signing for the webhook and verify `X-RevenueCat-Webhook-Signature` against the raw request body. Reject signatures older than 5 minutes. Keep the signing secret in the Keychain.
4. **Filtering:** ignore repeats by event `id`, since RevenueCat can send one more than once. Answer 200 but publish nothing when there's no live session or the purchase was made before it started.
5. **Event:** a new `purchase` kind and `revenueCat` source, in the community category. It needs an icon, a color, row colors and a place in `Confetti.triggers`. It has no author, so it stays out of the top supporter capsule.
6. **App:** an Integrations section with the secret and status, Simulator samples and tests.

## Check first

Do these off stream, because they show revenue, a secret and the tailnet's name.

- **RevenueCat plan:** some legacy plans don't include webhooks. See whether Integrations → Webhooks allows adding one. The current Pro plan includes them. It's free under $2,500 in monthly tracked revenue, then 1%.
- **Funnel on macOS:** Tailscale's docs disagree about which Mac versions support it. One line says only the open source version does, and another says the App Store and Standalone versions can share ports. The installed version, 1.106.7, has the command, but Funnel isn't set up.
- **Turning on Funnel:** needs approval in Tailscale's web page, which adds HTTPS certificates and a policy setting to the tailnet.
- **Public name:** the Mac's Tailscale name becomes publicly discoverable. Rename it first if that matters.

## Alternatives considered

- **Polling RevenueCat's API:** it has no project-wide list of recent purchases, only totals and lookups for one customer at a time.
- **Hosted relay:** a small script on the Mimir site's DreamHost server that saves events for the app to poll. It avoids a public address on the Mac but adds a server piece to maintain. This is the fallback if Funnel doesn't work.
- **Router on the tailnet:** an always-on Mac that forwards events to whichever device runs the widget. It isn't needed, because RevenueCat can send to several webhook addresses, one for each Mac.

PayPal donations in the [to-do list](TODO.md) also need a public address, so they could use the same listener.

## Sources

- [RevenueCat webhooks](https://www.revenuecat.com/docs/integrations/webhooks)
- [RevenueCat event types and fields](https://www.revenuecat.com/docs/integrations/webhooks/event-types-and-fields)
- [RevenueCat pricing](https://www.revenuecat.com/pricing/)
- [Tailscale Funnel](https://tailscale.com/docs/features/tailscale-funnel)
- [Tailscale Funnel command](https://tailscale.com/docs/reference/tailscale-cli/funnel)
