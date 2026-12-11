import json
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def assert_balanced_qml(testcase, path):
    text = path.read_text(encoding="utf-8")
    stack = []
    state = "code"
    quote = ""
    index = 0
    pairs = {"}": "{", ")": "(", "]": "["}
    while index < len(text):
        char = text[index]
        next_char = text[index + 1] if index + 1 < len(text) else ""
        if state == "code":
            if char == "/" and next_char == "/":
                state = "line"
                index += 2
                continue
            if char == "/" and next_char == "*":
                state = "block"
                index += 2
                continue
            if char in "'\"`":
                state = "string"
                quote = char
            elif char in "({[":
                stack.append(char)
            elif char in ")}]":
                testcase.assertTrue(stack, f"unmatched {char} in {path.name}")
                testcase.assertEqual(stack.pop(), pairs[char], f"mismatched {char} in {path.name}")
        elif state == "line":
            if char == "\n":
                state = "code"
        elif state == "block":
            if char == "*" and next_char == "/":
                state = "code"
                index += 2
                continue
        elif state == "string":
            if char == "\\":
                index += 2
                continue
            if char == quote:
                state = "code"
        index += 1
    testcase.assertEqual(state, "code", f"unterminated {state} in {path.name}")
    testcase.assertFalse(stack, f"unclosed delimiters in {path.name}: {stack[-3:]}")


class WidgetContractTests(unittest.TestCase):
    def test_manifest_declares_bar_widget_entrypoint(self):
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["kinds"], ["bar-widget"])
        self.assertEqual(manifest["entryPoints"]["barWidget"], "Panel.qml")

    def test_qml_sources_are_balanced(self):
        assert_balanced_qml(self, ROOT / "Main.qml")
        assert_balanced_qml(self, ROOT / "Panel.qml")
        assert_balanced_qml(self, ROOT / "GlassPanel.qml")
        assert_balanced_qml(self, ROOT / "ContributionGrid.qml")
        assert_balanced_qml(self, ROOT / "Agent.qml")

    def test_liquid_glass_and_reload_contracts(self):
        panel = (ROOT / "Panel.qml").read_text(encoding="utf-8")
        glass = (ROOT / "GlassPanel.qml").read_text(encoding="utf-8")
        agent = (ROOT / "Agent.qml").read_text(encoding="utf-8")
        main = (ROOT / "Main.qml").read_text(encoding="utf-8")

        self.assertIn("ArcDock.ArcConfig", panel)
        self.assertIn("GlassPanel", panel)
        self.assertIn("glassBackground", panel)
        self.assertIn("glassSheen", glass)
        self.assertIn("GradientStop", glass)
        self.assertIn("parsedText", agent)
        self.assertIn("reloadRecords", main)

    def test_antigravity_collector_merges_discovered_and_transcript_models(self):
        collector_path = Path.home() / ".config" / "omarchy" / "agents" / "collectors" / "antigravity.py"
        if collector_path.is_file():
            src = collector_path.read_text(encoding="utf-8")
            self.assertIn("antigravity-models.json", src)
            self.assertIn("merged_models", src)
            self.assertIn("timeout=8", src)

    def test_main_preserves_optional_account_and_model_fields(self):
        source = (ROOT / "Main.qml").read_text(encoding="utf-8")
        for field in ("providerId", "accountId", "accountName", "accountEmail", "currentModel", "availableModels", "recentDaysByModel", "activeDates", "dailyTokens"):
            self.assertIn(field, source)
        self.assertIn("providerFamilyId", source)
        self.assertIn("providerSnapshot", source)
        for field in ("usageStatusText", "authHelpText", "updatedAt"):
            self.assertIn(field, source)

    def test_panel_scopes_model_and_account_state_per_record(self):
        source = (ROOT / "Panel.qml").read_text(encoding="utf-8")
        for marker in ("selectedModelId", "limitWindows(provider, selectedModelId)", "accountOptionsFor", "Account-wide", "recentDaysByModel", "tokenTotal"):
            self.assertIn(marker, source)
        self.assertIn("recordKey", source)

    def test_overview_sort_handles_missing_windows_and_stable_ties(self):
        source = (ROOT / "Panel.qml").read_text(encoding="utf-8")
        for marker in ("overviewSortMode: \"all\"", "overviewAgents", "filterAgentList", "sortAgentList", "hasSessionWindow", "hasWeeklyWindow", "sortModeDescription", "sortModeTitle", "kind: windowIsLong", "period: windowPeriod"):
            self.assertIn(marker, source)

    def test_overview_filters_are_window_status_views(self):
        source = (ROOT / "Panel.qml").read_text(encoding="utf-8")
        overview = source.split("// ---------- Overview: All Agents & Windows", 1)[1].split("// ---------- Status", 1)[0]

        self.assertIn('overviewSortMode: "all" // "all", "session", "weekly"', source)
        self.assertIn("primaryWindow", source)
        self.assertIn('selectedModel = "__all__"', source)
        self.assertIn("lowest remaining first", source)
        self.assertIn("setOverviewMode", source)
        self.assertIn('text: "5h"', overview)
        self.assertIn('text: "Weekly"', overview)
        self.assertIn('text: "All"', overview)
        self.assertIn('root.overviewSortMode === "session"', overview)
        self.assertIn('root.overviewSortMode === "weekly"', overview)
        self.assertNotIn('text: "Name"', overview)
        self.assertNotIn('text: "Tokens"', overview)
        self.assertNotIn("agentModelDropdown", overview)
        self.assertNotIn("todaySummaryText", overview)
        self.assertNotIn("modelData.models", overview)
        self.assertIn('visible: !root.isOverview && (root.models.length > 0 || root.modelFilterText !== "")', source)

    def test_overview_only_shows_authenticated_agents(self):
        source = (ROOT / "Panel.qml").read_text(encoding="utf-8")
        self.assertIn("function isAgentAuthed(p)", source)
        self.assertIn("if (!isAgentAuthed(p)) continue", source)
        self.assertIn("root.overviewAgents.length === 1 ? \"1 active agent · window status\"", source)

    def test_readme_documents_additive_record_contract(self):
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        for field in ("providerId", "accountId", "accountName", "currentModel", "availableModels", "recentDaysByModel"):
            self.assertIn(f"`{field}`", readme)

    def test_adrs_exist_and_conform_to_contract(self):
        decisions_dir = ROOT / "docs" / "decisions"
        self.assertTrue(decisions_dir.is_dir(), "docs/decisions/ must exist")
        index = (decisions_dir / "README.md").read_text(encoding="utf-8")
        self.assertIn("Architecture Decision Records", index)

        adrs = [
            "ADR-001-file-based-state-and-modular-collectors.md",
            "ADR-002-multi-account-isolation-and-additive-schema.md",
            "ADR-003-overview-board-window-prioritization.md",
            "ADR-004-cross-device-snapshot-synchronization.md",
            "ADR-005-neo-tactile-brand-identity-and-design-system.md",
            "ADR-006-dual-scope-contribution-heatmap-grid.md",
        ]
        for adr in adrs:
            path = decisions_dir / adr
            self.assertTrue(path.is_file(), f"{adr} must exist")
            content = path.read_text(encoding="utf-8")
            for section in ("## Status", "## Date", "## Context", "## Decision", "## Consequences"):
                self.assertIn(section, content, f"{adr} missing {section}")
            self.assertIn(adr, index, f"ADR index must link to {adr}")

    def test_readme_and_agent_reference_adrs(self):
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        self.assertIn("docs/decisions/README.md", readme)
        self.assertIn("Architecture Decision Records", readme)

        agent = (ROOT / "AGENT.md").read_text(encoding="utf-8")
        self.assertIn("docs/decisions/", agent)

    def test_contribution_grid_contract(self):
        grid_file = ROOT / "ContributionGrid.qml"
        self.assertTrue(grid_file.is_file(), "ContributionGrid.qml must exist")
        grid_source = grid_file.read_text(encoding="utf-8")
        for marker in ("property var providers", "property var provider", "property color accentColor", "title", "gridData", "weeksCount", "cellSize"):
            self.assertIn(marker, grid_source)

        panel_source = (ROOT / "Panel.qml").read_text(encoding="utf-8")
        self.assertIn("ContributionGrid", panel_source)
        self.assertIn('title: "AI ACTIVITY CADENCE · ALL AGENTS"', panel_source)
        self.assertIn('title: (root.provider ? root.provider.providerName.toUpperCase() : "AGENT") + " CADENCE"', panel_source)


if __name__ == "__main__":
    unittest.main()
