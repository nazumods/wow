# Warbandeer External

**A mailbox between your Warbandeer addons and the Warbandeer desktop app.** An addon can't open
a network connection or write files, so this addon gives the two sides a safe place to leave each other
messages. It has no window and does nothing on its own: other addons use it, and the desktop app reads
and writes its files.

## What to expect

- **It only syncs on `/reload` or logout.** WoW writes addon data to disk only then, so a message an
  addon queues reaches the desktop app after your next `/reload`. Data the desktop app sends back shows up
  the next time the addon loads (login or `/reload`), never live.
- **Data from the desktop app can be old.** Other addons can see when it was written and should say so
  rather than show stale numbers as current.
- **Nothing here is private.** Any addon can read the queues and you can edit the files. No passwords or
  tokens ever go through it.

## Commands

| Command | What it does |
|---|---|
| `/wbext` | Shows how many messages are waiting for the desktop app, whether any were dropped unsent, and when the desktop app last wrote the inbox. |

## For addon authors

Add `Warbandeer_External` to `## OptionalDeps` and check `WarbandeerExternalApi` exists:

| Method | Returns |
|---|---|
| `Push(kind, payload)` | `id`, or `nil, reason`. Queues a message; `payload` is a table of plain data (strings, numbers, booleans, tables), keep it small. |
| `Get(key)` | A value the desktop app put in the inbox, or `nil`. |
| `WrittenAt()` | Epoch seconds of the desktop app's last write; `0` if it never wrote one. |
| `IsStale(maxAgeSeconds)` | `true` when the inbox is older than that, or was never written. |

## Saved data

`WarbandeerExternalDB` (account-wide): the outbox and its bookkeeping. `inbox.lua` in the addon folder is
written by the desktop app; an addon update replaces it with an empty stub until the desktop app writes it
again.

## Requires

LibNAddOn.
