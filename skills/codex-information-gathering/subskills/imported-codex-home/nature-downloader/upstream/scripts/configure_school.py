#!/usr/bin/env python3
"""Command line helper for literature-downloader school configuration."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src"
if str(SRC) not in sys.path:
    sys.path.insert(0, str(SRC))

from config import SCHEMA_FILE, jsonschema, load_config, profile_revision, public_entry, save_config, validate  # noqa: E402
from health_check import health_check  # noqa: E402
from schools_loader import list_school_names  # noqa: E402
from wizard import Wizard, infer_access_from_url  # noqa: E402


def cmd_preset(args: argparse.Namespace) -> int:
    if not list_school_names():
        return no_presets()
    Wizard().configure_from_preset(args.school)
    print(json.dumps({"ok": True, "saved": True, "source": "preset"}))
    return 0


def cmd_url(args: argparse.Namespace) -> int:
    inferred = Wizard().configure_from_resource_url(args.url)["inferred"]
    print(json.dumps({"ok": True, "saved": True, "entry_type": inferred["entry_type"],
                      "auth_type": inferred["auth_type"], "sso_domain": inferred["sso_domain"]}))
    return 0


def cmd_infer(args: argparse.Namespace) -> int:
    route = infer_access_from_url(args.url)
    print(json.dumps({"ok": True, "entry_type": route["entry_type"], "auth_type": route["auth_type"],
                      "has_callback": bool(route.get("service_host")), "saved": False}))
    return 0


def cmd_show(_: argparse.Namespace) -> int:
    cfg = load_config()
    if cfg is None:
        print(json.dumps({"ok": False, "configured": False, "message": "尚未配置"}, ensure_ascii=False))
        return 2
    errors = validate(cfg)
    print(json.dumps({"ok": not errors, "configured": True, "errors": errors,
                      "schema_checked": not errors and jsonschema is not None and SCHEMA_FILE.is_file(),
                      "discovery_set": bool(cfg.get("discovery"))}, ensure_ascii=False))
    return 0 if not errors else 1


def cmd_cnki_url(args: argparse.Namespace) -> int:
    original = profile_revision()
    cfg = load_config()
    if cfg is None:
        print(json.dumps({"ok": False, "configured": False, "message": "尚未配置"}, ensure_ascii=False))
        return 2
    if validate(cfg):
        raise ValueError("Invalid configuration")
    cfg.setdefault("discovery", {})["cnki_url"] = public_entry(args.url)
    save_config(cfg, expected_revision=original)
    print(json.dumps({"ok": True, "saved": True}))
    return 0


def cmd_health(args: argparse.Namespace) -> int:
    result = health_check(force=args.force)
    print(json.dumps({"ok": bool(result.get("ok")), "cached": result.get("cached", False),
                      "checks": len(result.get("details", []))}))
    return 0 if result.get("ok") else 1


def no_presets() -> int:
    print(json.dumps({"ok": False, "error": "presets_unavailable", "hint": "Use infer with a public library URL."}))
    return 2


def cmd_list(_: argparse.Namespace) -> int:
    names = list_school_names()
    if not names:
        return no_presets()
    for name in names:
        print(name)
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Configure school access for nature-downloader.")
    sub = parser.add_subparsers(dest="command", required=True)

    preset = sub.add_parser("preset", help="Configure from bundled school preset.")
    preset.add_argument("school", help="School name or alias, for example 上海交通大学 / 交大 / SJTU")
    preset.set_defaults(func=cmd_preset)

    url = sub.add_parser("url", help="Configure from a library resource portal or public database entry.")
    url.add_argument("url", help="Library resource/database portal URL.")
    url.set_defaults(func=cmd_url)

    infer = sub.add_parser("infer", help="Infer access route from a library resource URL without saving.")
    infer.add_argument("url", help="Library resource/database portal URL.")
    infer.set_defaults(func=cmd_infer)

    show = sub.add_parser("show", help="Show validation status without private values.")
    show.set_defaults(func=cmd_show)

    cnki_url = sub.add_parser("cnki-url", help="Save the CNKI entry URL for Chinese literature downloads.")
    cnki_url.add_argument("url", help="CNKI entry URL from the library portal, or the public CNKI search entry.")
    cnki_url.set_defaults(func=cmd_cnki_url)

    health = sub.add_parser("health", help="Run connectivity health check.")
    health.add_argument("--force", action="store_true", help="Ignore cached health result.")
    health.set_defaults(func=cmd_health)

    list_cmd = sub.add_parser("list", help="List bundled school presets.")
    list_cmd.set_defaults(func=cmd_list)

    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return args.func(args)
    except (ValueError, OSError):
        print(json.dumps({"ok": False, "error": "invalid_input_or_unreadable_configuration"}))
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
