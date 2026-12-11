"""AT-SPI2 accessibility tree inspection and semantic action execution for Arch Linux."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any

try:
    import gi

    gi.require_version("Atspi", "2.0")
    from gi.repository import Atspi

    ATSPI_IMPORT_OK = True
except Exception:
    Atspi = None  # type: ignore[assignment]
    ATSPI_IMPORT_OK = False


@dataclass
class AtspiNodeRef:
    index: int
    accessible: Any
    dto: dict[str, Any]


class AtspiBackend:
    """Walks AT-SPI2 trees for a target window and exposes indexed Aspi nodes."""

    def __init__(self) -> None:
        self._last_nodes_by_window: dict[str, dict[int, AtspiNodeRef]] = {}

    @staticmethod
    def is_available() -> bool:
        return ATSPI_IMPORT_OK and Atspi is not None

    def capture_window_tree(
        self,
        window: dict[str, Any],
        max_nodes: int = 250,
    ) -> tuple[dict[str, Any], dict[str, Any], list[str]]:
        """Return (tree_dto, focused_element_dto, notes)."""
        notes: list[str] = []
        empty_focused = {
            "index": None,
            "displayRole": None,
            "title": None,
            "description": None,
            "secondaryActions": [],
        }

        if not self.is_available():
            notes.append("PyGObject Atspi is unavailable; using Hyprland window metadata and screenshots.")
            return self._empty_tree(), empty_focused, notes

        target_pid = int(window.get("pid") or 0)
        target_title = str(window.get("title") or "").strip().lower()
        window_id = str(window.get("windowID") or "")

        try:
            desktop = Atspi.get_desktop(0)
            if desktop is None:
                notes.append("AT-SPI2 desktop returned None.")
                return self._empty_tree(), empty_focused, notes

            app_node = self._find_app_for_pid(desktop, target_pid, str(window.get("bundleID") or ""))
            if app_node is None:
                notes.append(
                    "No AT-SPI2 accessibility tree exposed for this app (enable toolkit-accessibility or use screenshot coordinates)."
                )
                return self._empty_tree(), empty_focused, notes

            root_window = self._find_window_in_app(app_node, target_title)
            if root_window is None:
                notes.append("Matched AT-SPI2 app, but it exposed no window children.")
                return self._empty_tree(), empty_focused, notes

            nodes: list[dict[str, Any]] = []
            refs: dict[int, AtspiNodeRef] = {}
            rendered_lines: list[str] = []
            focused = dict(empty_focused)
            truncated = False

            stack: list[tuple[Any, int]] = [(root_window, 0)]
            while stack:
                if len(nodes) >= max_nodes:
                    truncated = True
                    break
                acc, depth = stack.pop()
                if acc is None or depth > 14:
                    continue

                dto = self._serialize_accessible(acc, index=len(nodes))
                if dto is not None:
                    idx = dto["index"]
                    nodes.append(dto)
                    refs[idx] = AtspiNodeRef(index=idx, accessible=acc, dto=dto)

                    label = dto.get("title") or dto.get("description") or (dto.get("value") or {}).get("preview")
                    if label:
                        rendered_lines.append(f"[{idx}] {dto['displayRole']}: {label}")
                    if "focused" in dto.get("flags", []):
                        focused = {
                            "index": idx,
                            "displayRole": dto["displayRole"],
                            "title": dto.get("title"),
                            "description": dto.get("description"),
                            "secondaryActions": dto.get("secondaryActions", []),
                        }

                try:
                    child_count = min(int(acc.get_child_count()), 120)
                except Exception:
                    child_count = 0
                for i in range(child_count - 1, -1, -1):
                    try:
                        child = acc.get_child_at_index(i)
                        if child is not None:
                            stack.append((child, depth + 1))
                    except Exception:
                        continue

            if window_id:
                self._last_nodes_by_window[window_id] = refs

            tree_dto = {
                "nodeCount": len(nodes),
                "truncated": truncated,
                "renderedText": "\n".join(rendered_lines[:150]),
                "nodes": nodes,
            }
            return tree_dto, focused, notes
        except Exception as exc:
            notes.append(f"AT-SPI2 traversal fell back cleanly: {exc}")
            return self._empty_tree(), empty_focused, notes

    def get_cached_node(self, window_id: str, element_index: int) -> AtspiNodeRef | None:
        return self._last_nodes_by_window.get(window_id, {}).get(element_index)

    def perform_action(self, window_id: str, element_index: int, action_name: str | None = None) -> tuple[bool, str]:
        ref = self.get_cached_node(window_id, element_index)
        if ref is None:
            return False, f"Element index {element_index} is not cached for window {window_id}."
        try:
            action_iface = ref.accessible.get_action_iface()
            if action_iface is None:
                return False, "Target AT-SPI2 element does not implement Action."
            n = int(action_iface.get_n_actions())
            if n <= 0:
                return False, "Target AT-SPI2 element exposes 0 actions."
            chosen = 0
            if action_name:
                wanted = action_name.strip().lower()
                found = None
                for i in range(n):
                    name = (action_iface.get_action_name(i) or "").strip().lower()
                    if name == wanted or wanted in name:
                        found = i
                        break
                if found is None:
                    return False, f"Action '{action_name}' not exposed by element {element_index}."
                chosen = found
            ok = bool(action_iface.do_action(chosen))
            actual_name = action_iface.get_action_name(chosen) or f"action_{chosen}"
            return ok, f"AT-SPI2 do_action('{actual_name}') -> {ok}"
        except Exception as exc:
            return False, f"AT-SPI2 action error: {exc}"

    def set_value(self, window_id: str, element_index: int, value: str) -> tuple[bool, str]:
        ref = self.get_cached_node(window_id, element_index)
        if ref is None:
            return False, f"Element index {element_index} is not cached for window {window_id}."
        try:
            editable = ref.accessible.get_editable_text_iface()
            if editable is not None:
                ok = bool(editable.set_text_contents(value))
                return ok, f"AT-SPI2 EditableText.set_text_contents -> {ok}"
            val_iface = ref.accessible.get_value_iface()
            if val_iface is not None:
                numeric = float(value)
                ok = bool(val_iface.set_current_value(numeric))
                return ok, f"AT-SPI2 Value.set_current_value({numeric}) -> {ok}"
            return False, "Target AT-SPI2 element supports neither EditableText nor Value."
        except Exception as exc:
            return False, f"AT-SPI2 set_value error: {exc}"

    @staticmethod
    def _empty_tree() -> dict[str, Any]:
        return {"nodeCount": 0, "truncated": False, "renderedText": "", "nodes": []}

    @staticmethod
    def _find_app_for_pid(desktop: Any, target_pid: int, bundle_id: str) -> Any | None:
        count = int(desktop.get_child_count())
        name_fallback = None
        needle = bundle_id.lower()
        for i in range(count):
            try:
                app = desktop.get_child_at_index(i)
                if app is None:
                    continue
                if target_pid and int(app.get_process_id()) == target_pid:
                    return app
                app_name = (app.get_name() or "").lower()
                if needle and app_name and (needle in app_name or app_name in needle):
                    name_fallback = app
            except Exception:
                continue
        return name_fallback

    @staticmethod
    def _find_window_in_app(app_node: Any, target_title: str) -> Any | None:
        count = int(app_node.get_child_count())
        if count <= 0:
            return None
        first = None
        for i in range(count):
            try:
                child = app_node.get_child_at_index(i)
                if child is None:
                    continue
                if first is None:
                    first = child
                name = (child.get_name() or "").strip().lower()
                if target_title and name and (target_title in name or name in target_title):
                    return child
            except Exception:
                continue
        return first

    @staticmethod
    def _serialize_accessible(acc: Any, index: int) -> dict[str, Any] | None:
        try:
            role = (acc.get_role_name() or "unknown").strip()
            name = (acc.get_name() or "").strip() or None
            desc = (acc.get_description() or "").strip() or None

            flags: list[str] = []
            state_set = acc.get_state_set()
            if state_set is not None:
                for state_name, enum_val in (
                    ("focused", Atspi.StateType.FOCUSED),
                    ("focusable", Atspi.StateType.FOCUSABLE),
                    ("selected", Atspi.StateType.SELECTED),
                    ("editable", Atspi.StateType.EDITABLE),
                    ("enabled", Atspi.StateType.ENABLED),
                    ("visible", Atspi.StateType.VISIBLE),
                    ("showing", Atspi.StateType.SHOWING),
                ):
                    if state_set.contains(enum_val):
                        flags.append(state_name)

            actions: list[str] = []
            try:
                action_iface = acc.get_action_iface()
                if action_iface is not None:
                    for i in range(min(int(action_iface.get_n_actions()), 10)):
                        aname = (action_iface.get_action_name(i) or "").strip()
                        if aname:
                            actions.append(aname)
                    if actions:
                        flags.append("actionable")
            except Exception:
                pass

            value_dto = None
            try:
                text_iface = acc.get_text_iface()
                if text_iface is not None:
                    n_chars = int(text_iface.get_character_count())
                    if n_chars > 0:
                        raw_text = text_iface.get_text(0, min(n_chars, 200))
                        value_dto = {
                            "kind": "string",
                            "preview": raw_text,
                            "length": n_chars,
                            "truncated": n_chars > 200,
                        }
            except Exception:
                pass

            frame_dto = None
            try:
                comp = acc.get_component_iface()
                if comp is not None:
                    rect = comp.get_extents(Atspi.CoordType.SCREEN)
                    if rect.width > 0 and rect.height > 0:
                        frame_dto = {
                            "x": float(rect.x),
                            "y": float(rect.y),
                            "width": float(rect.width),
                            "height": float(rect.height),
                        }
            except Exception:
                pass

            if not name and not desc and value_dto is None and not actions and frame_dto is None:
                return None

            return {
                "index": index,
                "displayRole": role,
                "title": name,
                "description": desc,
                "value": value_dto,
                "flags": flags,
                "secondaryActions": actions,
                "frameAppKit": frame_dto,
            }
        except Exception:
            return None
