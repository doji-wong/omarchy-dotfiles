#!/usr/bin/python3
"""Query compatible conversion target formats for a file using SimplyConvertFile."""

import json
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True

_PLUGIN_ROOT = Path(__file__).resolve().parent.parent
_BACKEND_PATH = _PLUGIN_ROOT / "backend"
_CONFIG_DIR = _BACKEND_PATH / "simplyconvertfile" / "config"
_CACHE_PATH = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "omarchy" / "morph-formats-v1.json"


def _ensure_backend_path() -> None:
    if _BACKEND_PATH.exists() and str(_BACKEND_PATH) not in sys.path:
        sys.path.insert(0, str(_BACKEND_PATH))


def _config_stamp():
    stamp = []
    for name in ("settings.json", "user_settings.json", "formats.py"):
        p = _CONFIG_DIR / name
        try:
            st = p.stat()
            stamp.append([name, st.st_mtime_ns, st.st_size])
        except OSError:
            stamp.append([name, None, None])
    return stamp


def _detect_category_from_group(group) -> str:
    if not group:
        return "other"
    name = str(group).lower()
    if "image" in name:
        return "image"
    if "video" in name:
        return "video"
    if "audio" in name:
        return "audio"
    if "document" in name or "office" in name or "pdf" in name:
        return "document"
    if "spreadsheet" in name:
        return "spreadsheet"
    if "presentation" in name:
        return "presentation"
    if "archive" in name:
        return "archive"
    if "markup" in name or "data" in name:
        return "data"
    return "other"


def _build_format_index() -> dict:
    _ensure_backend_path()
    from simplyconvertfile.config import format_config
    from simplyconvertfile.config.settings import settings_manager
    from simplyconvertfile.utils.validation import FileValidator

    all_formats = set()
    for group in format_config._format_groups.values():
        all_formats.update(group.formats)

    aliases = dict(settings_manager.get("format_aliases", {}) or {})
    lookup_formats = set(all_formats) | {str(k).upper() for k in aliases.keys()}

    formats_table = {}
    for fmt in sorted(lookup_formats):
        group = format_config.get_format_group(fmt)
        if not group:
            continue
        available = list(FileValidator.get_available_formats(fmt))
        default_fmt = FileValidator.get_default_format(fmt) or ""
        formats_table[fmt] = {
            "category": _detect_category_from_group(group),
            "available": available,
            "default": default_fmt,
        }

    return {
        "stamp": _config_stamp(),
        "sorted_formats": sorted(all_formats, key=len, reverse=True),
        "formats": formats_table,
    }


def _load_format_index() -> dict:
    stamp = _config_stamp()
    try:
        if _CACHE_PATH.exists():
            with open(_CACHE_PATH, "r", encoding="utf-8") as f:
                cached = json.load(f)
            if isinstance(cached, dict) and cached.get("stamp") == stamp and "formats" in cached:
                return cached
    except Exception:
        pass

    index = _build_format_index()
    try:
        _CACHE_PATH.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = _CACHE_PATH.with_suffix(".tmp")
        with open(tmp_path, "w", encoding="utf-8") as f:
            json.dump(index, f, separators=(",", ":"))
        os.replace(tmp_path, _CACHE_PATH)
    except Exception:
        pass
    return index


def _extract_file_format(file_path: Path, sorted_formats: list[str]) -> str:
    if not file_path.suffix:
        return ""
    filename_lower = file_path.name.lower()
    for format_name in sorted_formats:
        if filename_lower.endswith("." + format_name.lower()):
            return format_name
    return file_path.suffix[1:].upper()


def _common_formats(source_formats: list[str], formats_table: dict) -> list[str]:
    if not source_formats:
        return []
    sets = [set((formats_table.get(fmt) or {}).get("available") or ()) for fmt in source_formats]
    common = set.intersection(*sets) if sets else set()
    if len(source_formats) > 1:
        producible = set()
        for s in sets:
            producible.update(s)
        common.update(set(source_formats) & producible)
    return sorted(common)


def query_formats(raw_paths: list[str]) -> dict:
    try:
        if not raw_paths:
            return {"valid": False, "error": "Nenhum arquivo especificado."}

        index = _load_format_index()
        sorted_formats = index["sorted_formats"]
        formats_table = index["formats"]

        file_paths = [Path(p).resolve() for p in raw_paths]

        if len(file_paths) == 1:
            file_path = file_paths[0]
            if not file_path.exists() or not file_path.is_file():
                return {"valid": False, "error": f"Arquivo não encontrado ou inválido: {file_path.name}"}

            source_fmt = _extract_file_format(file_path, sorted_formats)
            entry = formats_table.get(source_fmt) if source_fmt else None
            if not entry:
                return {"valid": False, "error": f"Formato não suportado para {file_path.name}"}

            available = list(entry["available"])
            if not available:
                return {"valid": False, "error": f"Nenhum formato de conversão disponível para {source_fmt}"}

            default_fmt = entry["default"]
            return {
                "valid": True,
                "batch": False,
                "files": [str(file_path)],
                "filename": file_path.name,
                "source_format": source_fmt,
                "category": entry["category"],
                "available_formats": available,
                "default_format": default_fmt or available[0],
            }

        # Batch mode
        valid_files = []
        source_formats = []
        errors = []
        for file_path in file_paths:
            if not file_path.exists():
                errors.append(f"Arquivo não encontrado: {file_path.name}")
                continue
            if not file_path.is_file():
                errors.append(f"Caminho inválido: {file_path.name}")
                continue
            fmt = _extract_file_format(file_path, sorted_formats)
            entry = formats_table.get(fmt) if fmt else None
            if not entry:
                errors.append(f"Formato não suportado: {file_path.name}")
                continue
            valid_files.append(file_path)
            if fmt not in source_formats:
                source_formats.append(fmt)

        if not valid_files:
            return {
                "valid": False,
                "batch": True,
                "error": errors[0] if errors else "Nenhum arquivo válido selecionado para conversão.",
            }

        if not source_formats:
            return {
                "valid": False,
                "batch": True,
                "error": "Não foi possível identificar o formato dos arquivos selecionados.",
            }

        available = _common_formats(source_formats, formats_table)
        if not available:
            return {
                "valid": False,
                "batch": True,
                "error": f"Nenhum formato de conversão em comum para: {', '.join(source_formats)}",
            }

        categories = {formats_table[fmt]["category"] for fmt in source_formats}
        cat = next(iter(categories)) if len(categories) == 1 else "other"
        first_fmt = source_formats[0]
        default_fmt = formats_table[first_fmt]["default"]

        return {
            "valid": True,
            "batch": True,
            "files": [str(f) for f in valid_files],
            "filename": f"{len(valid_files)} arquivos",
            "source_format": f"{len(valid_files)} ARQUIVOS" if len(source_formats) > 1 else first_fmt,
            "category": cat,
            "available_formats": available,
            "default_format": default_fmt if default_fmt in available else available[0],
        }
    except Exception as e:
        return {"valid": False, "error": f"Erro ao verificar formatos: {e}"}


def main():
    result = query_formats(sys.argv[1:])
    sys.stdout.write(json.dumps(result) + "\n")


if __name__ == "__main__":
    main()
