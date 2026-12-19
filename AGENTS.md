# Stream widget reporting

When the user starts a stream or asks to test milestone reporting, use the
`stream_widget` MCP server's `log_event` for the rest of that session. Stop
when the user ends the session or asks to pause reporting.

- Report a new task when work begins, meaningful results, significant blockers
  and their resolution, and completion. Skip routine steps and duplicate updates.
- Write one short, original sentence for viewers, at most 160 characters.
  For example, “Started updating the purchase window.”
- Never forward conversation text, private reasoning, credentials, personal
  details, file paths, code, commands or tool output. Skip the event if a safe
  summary isn't possible.
- Use `greet` only to test the connection. It doesn't publish a milestone.
