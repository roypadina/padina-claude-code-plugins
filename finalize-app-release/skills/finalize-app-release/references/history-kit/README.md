# HistoryKit 1.2.4

A history of an app's notifications: one entry per notification with every step it went through, and the notification's own buttons, still working. Three files:

| File | Goes into | Needs |
|---|---|---|
| [NoticeHistory.swift](Sources/HistoryKit/NoticeHistory.swift) | the target the app and its command line share | Foundation only, macOS 14 and Linux |
| [NoticeTimeline.swift](Sources/HistoryKit/NoticeTimeline.swift) | the app target | the file above, PadinaDesignSystem 0.1.6 or newer |
| [NoticeHistoryView.swift](Sources/HistoryKit/NoticeHistoryView.swift) | the app target | both files above |

An app with its own list of notifications leaves the last one out and puts `NoticeTimeline` into its rows. Copy them unchanged; `release-state.sh` warns when a copy differs. When they are in different targets, the app target needs one line of its own in any file: `@_exported import <SharedTarget>`. Worked example: Agent Reminders (`ReminderNotices.swift`, `HistoryPage.swift`).

An app without a main window keeps one `NoticeHistoryWindow(NoticeHistoryPage(feed: …, app: …, days: …).<its look>)` and shows it the way it shows its other windows (`AccessoryWindows`). It opens from the menu with ⌘Y.

`NoticeHistoryPage(shows:)` shows a part of the history, for an app that lists one account at a time. Setting `NoticeFeed.openID` opens an entry and scrolls to it.

The history **only listens**. Recording never throws, never waits and returns nothing, and no code decides anything from it. Pop-ups stay as they are.

## The contract

Everything here is fixed: Mac and Windows apps read each other's example files ([vectors.json](Tests/HistoryKitTests/vectors.json)). A new `what`, `who` or field is an addition; changing one is version 2.

### An entry

One notification, from the first time it is shown, held back or run by itself until it ends. A snooze does not end it. News that joins a pop-up on screen is a step of it. Its id is a UUID made where the notification is made, and it travels with the row, the snooze, the button and the late result. Never look an entry up by what it is about ("pull request 214"): two can be alive. An app whose notifications have a natural identity (a reminder's id and its due time) may make the UUID from that (`NoticeHistory.id(from:)`), so its command line finds it too.

| Field | What |
|---|---|
| `id` | UUID |
| `kind` | the app's own word, for the icon: `resume`, `review` |
| `title`, `place` | the two lines of the card, at most 200 characters each |
| `text` | only for an app whose user asked for it (My SMS): the message, sign-in codes hidden before it gets here |
| `refs` | ids to find the live object again: `{"reminder": "3f2a9c1e", "due": "1767273000"}`. Never anything to read |
| `steps` | oldest first |

### A step

| Field | What |
|---|---|
| `at` | when |
| `what` | `shown`, `joined`, `shownAgain`, `notShown`, `snoozed`, `acted`, `dismissed`, `closed`, `timedOut`, `replaced`, `resolved`, `runStarted`, `runFailed`, `agentMark`, `phoneSent`, `phoneFailed`, `phoneAnswered`, `interrupted` |
| `who` | `you`, `app`, `rule`, `agent`, `phone`, `elsewhere` |
| `code` | a word from a fixed list, never a sentence: the kit's (below) or the app's own |
| `name` | one name the user gave or knows: a rule, a session, a profile. At most 80 characters |
| `until` | for `snoozed` |

A step says what the app saw and no more: `phoneSent` is not "received", `runStarted` is not "finished". A closed notification is not "read".

Codes the kit has sentences for: `notShown`: `paused`, `muted`, `off`, `expired`, `snoozed`. `acted`: `opened`, `done`, `copied`, `reopened`, `undone`. `runStarted`: `resume`, `new`, `command`. `runFailed`: `folder`, `session`, `launcher`, `exit`. `agentMark`: `seen`, `done`. `replaced`: `newer`, `nextTime`. `resolved`: `elsewhere`, `merged`, `rescheduled`. `interrupted`: `quit`, `refused` (a click that did nothing, because the thing had changed). Everything else is the app's: it gives the sentence (`NoticeHistoryApp.words`), and without one the kit falls back to the sentence for the `what` alone.

A value this version does not know is kept as it is and written back unchanged.

### How it ended

Computed, never stored. The last step that says something counts; `phoneSent`, `phoneFailed`, `joined` and `interrupted` do not. One exception: `interrupted`/`quit` right after a `snoozed` ends the snooze (the app that would have brought it back was closed), so the line says that and not "Back at …". A `shown` right after a `runFailed` is that failure being shown, so the entry stays failed.

| Outcome | When | Card |
|---|---|---|
| `showing` | the last is `shown` or `shownAgain` and the app says it is still there | pale amber |
| `snoozed` | `snoozed` | pale blue, "Back at 15:30", with the day when it is another one: "Back Sat 09:00" |
| `missed` | `timedOut`, or `notShown` with `paused`, and nobody handled it at any time: no `acted`, `dismissed`, `closed`, `runStarted`, `agentMark`, `phoneAnswered` or `resolved`. A snooze is no handling | "Missed: …", pale amber while a button is left, else grey |
| `failed` | `runFailed` | coral, filled while it is the current failure |
| `handled` | `acted`, `runStarted`, `agentMark`, `phoneAnswered`, `resolved` | pale violet |
| `quiet` | the rest | grey |

### The order

By the last time it was shown or held back, newest first. Acting from the history does not move an entry.

### The buttons

`NoticeHistoryApp.live` returns the buttons for an entry as it is **now**, and one line of words when something is gone ("The meeting ended at 10:30."). Rules for every app:

1. The same buttons as on the pop-up, from the same function.
2. Making the list changes nothing: no search starts, no panel moves.
3. The object is found by `refs` and compared with the entry. **An old entry never acts on newer news.** It moved on: no button, and the line says so.
4. At the click the kit asks again and runs the button only if it is still in the new list.
5. Nothing that gives a permission, sends something again or cannot be taken back without the warning the pop-up had: the button opens that place instead.
6. At most three buttons with words; the rest goes under ⋯. One is filled only when the entry is missed, failed or still waiting.

### The file

`notices.jsonl` in the app's support folder, mode 0600. First line `{"notices":1}` (with `"limited":true` once the number limit has removed entries), then one JSON object per line: `{"entry":{…}}` starts an entry (its first step inside), `{"id":"…","step":{…}}` adds one. Dates are ISO 8601 in UTC with milliseconds.

- One lock file beside it (`notices.jsonl.lock`, `flock`), taken before the data file is opened, for every read that leads to a write and by every process. Waiting for it ends after two seconds (and for the next half minute nobody waits), and without the lock nothing is written.
- Order between processes is the order they get the lock. Each app queues its own writes in order, so a Clear removes everything recorded before it. A step for an entry that is not in the file is dropped, so nothing comes back after a Clear or delete.
- Clear, delete and trimming read the file under the lock and replace it by a temporary file (0600) in the same folder. They report failure; the user is told.
- A line that cannot be read is skipped, a half last line is closed off before the next write. A newer first line: the file is left alone and the history says so. No first line at all: moved to `notices.broken.jsonl`, which Clear and the age limit remove too.
- **Age:** the user's number of days, 1 to 365, 7 unless the app had its own. Counted from the last step. Trimmed at the app's start and once a day, never by a command line. Lowering the number deletes: say how many entries before it happens, and only then do it. When none would go, just save it.
- **Number:** no everyday limit. Over 50,000 entries the oldest go, and the page says so.
- **Steps:** at most 50 per entry. The first, the last time shown, the newest and your own stay longest.

### What never gets in

Message text (but see `text`), prompts, commands, output, error texts, folder paths, links, tokens, pairing and sign-in codes. An error is a code. Nothing of the history goes into logs or the usage report, its setting included. What the user deletes in the app is deleted here in the same action; Undo brings both back. Test it: put a marker word into every field of the source and look for it in the file.

Not recorded: previews, test notifications, tip and feedback cards, Welcome, Guide.
