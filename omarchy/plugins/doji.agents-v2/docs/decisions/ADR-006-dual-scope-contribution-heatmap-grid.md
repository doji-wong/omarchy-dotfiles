# ADR-006: Dual-Scope Contribution Heatmap Grid for Global and Per-Agent Activity Cadence

## Status
Accepted

## Date
2026-10-20

## Context
Developers using multiple AI coding agents (Antigravity, Claude Code, Codex, Fireworks) requested a GitHub-style contribution heatmap grid to visualize their AI coding frequency and momentum over time.

A key design tension arose regarding placement:
1. **Per-Agent Grid**: Showing the heatmap inside each agent's inspection tab isolates usage patterns per tool (e.g. Antigravity vs Codex cadence), rendered in each provider's distinctive brand color. However, secondary or infrequently used agents could appear sparse.
2. **Overview Grid**: Aggregating all agent activity into a single dashboard heatmap on the Overview page gives an immediate pulse of overall AI coding activity, but loses agent-specific granularity.

Furthermore, desktop status bar popovers operate under strict spatial constraints (~380px panel width) and require non-blocking, responsive UI rendering on Wayland.

## Decision
Implement a reusable, adaptive `ContributionGrid.qml` component rendered across **both** scopes:

1. **Global Unified Cadence on Overview**:
   - Aggregates active dates and token volumes across all enabled providers into a single unified punchcard.
   - Positioned beneath the rate limit triage cards, preserving ADR-003's quota triage priority while providing long-term activity momentum.
   - Styled with DOJI Telemetry Hyper Lime (`#D0FF00`) kinetic accents in alignment with ADR-005.

2. **Scoped Cadence on Individual Agent Tabs**:
   - Renders tool-specific contribution activity inside each agent's inspection tab directly below the 7-day token breakdown.
   - Tinted using the agent's active brand color (Google Blue for Antigravity, Anthropic Coral for Claude, OpenAI Green for Codex).

3. **Dynamic Responsive Layout**:
   - Dynamically calculates the number of weeks (12–22 weeks, ~3–5 months) based on available panel width.
   - Neo-tactile $G^2$ continuous curvature squircle cells (2px radius) with 5 intensity levels (0: inactive, 1: 1–35%, 2: 35–70%, 3: 70–90%, 4: peak/solid).
   - Highlights today's cell with an active border indicator.
   - Month transition headers ("Jul", "Aug", "Sep", "Oct") and day-of-week labels ("M", "W", "F").

4. **Interactive Hover Telemetry and Streak Tracking**:
   - Hovering any cell dynamically surfaces date, token volume, active status, and contributing agent names.
   - Default resting state tracks active days in the window, current streak (with 🔥 badge), and best streak.

5. **Additive Record Contract**:
   - `Main.qml` preserves and surfaces `activeDates` and `dailyTokens` without breaking legacy collectors or requiring file migrations.

## Alternatives Considered

### Overview Only
- **Pros**: Single place for all metrics; always dense and vibrant.
- **Cons**: Users cannot see how often they rely on a specific agent without switching tools.
- **Rejected**: Oversimplifies multi-agent workflows.

### Per-Agent Only
- **Pros**: Isolated telemetry per tool.
- **Cons**: Users lack a global view of their overall developer AI cadence; requires switching across tabs.
- **Rejected**: Misses the high-level pulse of developer activity.

## Consequences
- **Positive**:
  - Delivers both high-level developer activity cadence on Overview and deep tool-specific inspection on Agent tabs.
  - 100% responsive without horizontal scrolling across varied display scaling factors.
  - Zero performance overhead: pure declarative QML geometry with instantaneous in-memory date calculations.
- **Constraints**:
  - Historical token precision beyond 7 days relies on collectors preserving `dailyTokens` or `activeDates`.
