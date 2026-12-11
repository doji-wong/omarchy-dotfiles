# Today Card for the Desktop To-Do Widget

_Status: MVP built 2026-11-30. Stale state verified live; fresh-day section bars not yet seen on a real today note._

## Problem Statement
How might we turn the desktop note card into the one place that shows, at a glance, what to do right now today, with no stale lists, no confusing controls and no wasted space?

## Recommended Direction
Rebuild the left pane of the compact two-column card as **Now + overview**: "NOW", the first unchecked task in large readable type with its section as a caption and a single ✓, then one mini progress bar per section ("ERP for UVIA 0/2"), max three plus "+N more". Remove the fake scrubber, the "#1 / 14:48" labels, the prev/next arrows and the duplicate counts. The header reads "Today · Mon 30" and the count appears once.

Make the pinned note **date-aware**: `to-do/{{date}}.md` resolves to today's file. If it doesn't exist, show the latest note in that folder with a "Friday's list · 6 left — Start today" header. Start today creates today's note with the unchecked tasks under their original headings and never overwrites an existing file.

**The mascot shares the Now task**: its first thought on startup and after an agent finishes is always the first open task.

## Key Assumptions to Validate
- [ ] The first unchecked task is the right "Now". Check that recent notes are written in priority order.
- [ ] 3 section bars is enough. Count the sections in a typical day.
- [ ] The filename date is reliable. Confirm every to-do file is named `YYYY-MM-DD.md`.
- [ ] Carrying over only unchecked tasks under their headings is what's wanted. Try one real Start today.

## MVP Scope
**In:** compact focus pane redesign (Now + section bars), single count, no truncated titles; bridge `daily` + `start-today` commands; stale header + Start today button; `{{date}}` pins (current pin migrated); mascot Now-first thoughts.

**Out:** everything below.

## Not Doing (and Why)
- **Focus timer.** Glance-only usage; a timer you must start won't get started.
- **Prev/next stepping.** "Now" is always the first open task, so nothing needs browsing.
- **Time-of-day adaptive pane.** You can't build a glance habit if the layout keeps moving.
- **Auto carry-over.** Writing to the vault silently is risky; ask first.
- **Minimal/full style redesign.** Compact is the one in use.
- **Contrast pass.** Not flagged; bigger Now type helps anyway.

## Open Questions
- New note heading: `# To-Do List — Monday, November 30, 2026` (matches current format).
- When every task is done: show a "Day cleared" state.

## Addendum: Daily "update your tasks" prompt (2026-11-30)
- Each day, the first time the card sees today's note isn't started, a desktop notification asks "New day — update your tasks" with **Start today** / **Open list** actions.
- Ignored or dismissed → asked again every 3 hours until today's note exists. Never stacks (one prompt on screen at a time).
- Ask time is remembered in `~/.local/state/omarchy/desktop-widgets-daily-ask.json`, so shell restarts don't re-ask.
- The notch mascot also asks ("New day — update your to-do list?") as every other thought while the list is stale (poller emits `todosStale`).
