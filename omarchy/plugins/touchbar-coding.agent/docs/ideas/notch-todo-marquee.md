# Notch To-Do Marquee

_Status: MVP built 2026-11-30 (omarchy/ Linux notch). macOS Swift port not started._

## Problem Statement
How might we show a whole to-do reminder inside a fixed-width notch, at the moment you're most likely to act on it, without pulling your attention away while you're focused?

## Recommended Direction
Replace the 200px `ElideRight` label with a **fixed-width marquee that only scrolls when the text overflows**: hold 1.2s on the start, scroll at ~40px/s, hold 1s on the end, fade out. Short text stays still. Soft edge fades replace hard clipping. Drop the rotating "Next: / Don't forget:" prefixes. The mascot itself is the reminder, and the space goes back to the task.

**Trigger to-do thoughts on `done → idle`** (an agent just finished) as well as the existing 45s idle cadence. That's the gap between tasks, when you're surfacing anyway.

**The mascot "reads" along.** The marquee's scroll progress drives a `lookX` value on the scene, so the eyes sweep toward and along the text as it moves, tying the character directly to the reminder.

## Key Assumptions to Validate
- [ ] Long tasks are common enough to justify the marquee. Measure real vault task widths at 10px DemiBold.
- [ ] Popping after `done` feels helpful, not intrusive. Use it for 2 days, and add a cooldown if it nags.
- [ ] The eye sweep reads as "reading" at 30×28px across the pixel, sparkle and codex styles.

## MVP Scope
**In:**
- Marquee label in `AgentMascotWidget.qml`: fixed 200px slot, scroll only on overflow, one pass, edge fade mask (`MultiEffect`). Status text uses the same component and settles back on its start.
- `formatTodoThought` returns the bare task. No prefixes.
- `onLiveMoodChanged`: on `done`/`working → idle`, trigger a to-do thought and reset the cadence timer.
- Hold time adapts to text length; new thoughts and chimes wait while a marquee is running (`marqueeBusy`).
- `lookX` scene field passed through to `eyeDX` in each renderer's idle branch; the pixel mascot stands still (`readPose`) while reading.
- Tasks trimmed at a word boundary past 120 chars (was a hard cut at 80).

**Out:** everything below.

## Not Doing (and Why)
- **Click/middle-click to mark done.** Timing was chosen over interaction. First thing to add if reminders get read but not acted on.
- **Scroll-wheel skip/re-read.** Another input to learn; round-robin cycles back soon anyway.
- **Priority or due-date ordering.** Round-robin is fine until the daily list is long enough that order matters.
- **Marquee on every thought.** Constant motion in peripheral vision while coding is distracting. Motion should mean "there's more".
- **Growing the notch.** Fixed width chosen; a bar that jumps around is worse than scrolling text.
- **macOS Swift port.** Linux notch first; port to `Sources/main.swift` once it feels right.

## Open Questions
- Is the `working → idle` trigger (for collectors that skip `done`) too eager in practice?
- Does a 120-char task (~12s of scroll) feel too long? If so, lower `TODO_MAX_CHARS` or raise `marqueeSpeed`.
