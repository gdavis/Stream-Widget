# Stream widget reporting

When the user starts a stream or asks to test milestone reporting, use the
`stream_widget` MCP server for the rest of that session. Stop when the user
ends the session or asks to pause reporting.

- When work on a task begins, call `start_task` with what it is, such as
  “Fixing the restore button,” and set `type` so viewers see the right icon.
- When it's over, call `update_task` with the returned `id`, `status` set to
  `completed` or `failed`, and a `message` with the result, such as “Fixed the
  restore button.” Don't post the result again as a separate event.
- Between those, change a task's `message` only for a significant blocker or
  its resolution.
- Use `log_event` for a meaningful result that isn't part of a task. Skip
  routine steps and duplicate updates.
- `type` is the kind of work: `feature`, `bug`, `refactor`, `design`, `test`,
  `docs`, `performance` or `setup`. Leave it out if none fits.
- Write one short, original sentence for viewers, at most 160 characters.
  For example, “Started updating the purchase window.”
- Never forward conversation text, private reasoning, credentials, personal
  details, file paths, code, commands or tool output. Skip the event if a safe
  summary isn't possible.
- Use `greet` only to test the connection. It doesn't publish a milestone.
