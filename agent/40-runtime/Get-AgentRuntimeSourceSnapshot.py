#!/usr/bin/env python3
"""Create a non-secret runtime-source capability snapshot.

This module intentionally treats CC Switch as a read-only configuration broker.
It never reads provider payloads, endpoints, credentials, request logs, or auth
files, and it never changes provider or Codex state.
"""

from __future__ import annotations

import argparse
import json
import shutil
import sqlite3
import subprocess
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


SAFE_PROVIDER_COLUMNS = {"app_type", "is_current", "in_failover_queue"}
SAFE_PROXY_COLUMNS = {
    "app_type",
    "proxy_enabled",
    "auto_failover_enabled",
    "live_takeover_active",
}


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def table_columns(connection: sqlite3.Connection, table: str) -> set[str]:
    return {str(row[1]) for row in connection.execute(f'PRAGMA table_info("{table}")')}


def table_exists(connection: sqlite3.Connection, table: str) -> bool:
    row = connection.execute(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", (table,)
    ).fetchone()
    return row is not None


def probe_codex(skip_probe: bool) -> dict[str, Any]:
    executable = shutil.which("codex")
    result: dict[str, Any] = {
        "id": "codex-native",
        "source_kind": "native-agent-host",
        "status": "not-probed" if skip_probe else "unavailable",
        "executable_found": bool(executable),
        "executable_name": Path(executable).name if executable else "codex",
        "version": None,
        "capabilities": {
            "resume": None,
            "sandbox_flag": None,
            "approval_flag": None,
            "app_server": None,
        },
        "authority": "capability evidence only; execution retains the Codex host and owner gates",
    }
    if skip_probe:
        return result
    if not executable:
        result["reason"] = "codex executable was not discoverable in this process"
        return result

    warnings: list[str] = []
    try:
        completed = subprocess.run(
            [executable, "--version"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=5,
            check=False,
        )
        line = (completed.stdout or completed.stderr).strip().splitlines()
        if completed.returncode == 0 and line:
            result["version"] = line[0][:160]
        else:
            warnings.append("version probe did not return a successful version line")
    except Exception as exc:  # noqa: BLE001 - degradation is the compatibility contract
        warnings.append(f"version probe unavailable: {type(exc).__name__}")

    try:
        completed = subprocess.run(
            [executable, "--help"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=5,
            check=False,
        )
        help_text = f"{completed.stdout}\n{completed.stderr}".lower()
        if completed.returncode == 0:
            result["capabilities"] = {
                "resume": "resume" in help_text,
                "sandbox_flag": "--sandbox" in help_text,
                "approval_flag": "--ask-for-approval" in help_text,
                "app_server": "app-server" in help_text,
            }
        else:
            warnings.append("help capability probe returned a non-zero status")
    except Exception as exc:  # noqa: BLE001
        warnings.append(f"help capability probe unavailable: {type(exc).__name__}")

    result["status"] = "available" if result["version"] else "degraded"
    if warnings:
        result["warnings"] = warnings
    return result


def probe_cc_switch(root_text: str) -> dict[str, Any]:
    result: dict[str, Any] = {
        "id": "cc-switch",
        "source_kind": "configuration-broker",
        "status": "unavailable",
        "root_present": False,
        "database_present": False,
        "database_name": "cc-switch.db",
        "schema_version": None,
        "managed_apps": [],
        "proxy_apps": [],
        "codex_skill_count": None,
        "codex_mcp_count": None,
        "plan_only": True,
        "authority": "provider and proxy configuration source only; never Agent authority",
    }
    if not root_text:
        result["reason"] = "no local CC Switch profile was supplied"
        return result

    root = Path(root_text)
    result["root_present"] = root.is_dir()
    database = root / "cc-switch.db"
    result["database_present"] = database.is_file()
    if not database.is_file():
        result["reason"] = "the profiled CC Switch database is missing"
        return result

    warnings: list[str] = []
    try:
        uri = f"file:{database.resolve().as_posix()}?mode=ro"
        connection = sqlite3.connect(uri, uri=True, timeout=2)
        try:
            result["schema_version"] = int(connection.execute("PRAGMA user_version").fetchone()[0])

            if not table_exists(connection, "providers"):
                warnings.append("providers table is missing")
            else:
                columns = table_columns(connection, "providers")
                missing = sorted(SAFE_PROVIDER_COLUMNS - columns)
                if missing:
                    warnings.append("providers safe-column contract changed")
                else:
                    rows = connection.execute(
                        "SELECT app_type, COUNT(*), "
                        "SUM(CASE WHEN is_current = 1 THEN 1 ELSE 0 END), "
                        "SUM(CASE WHEN in_failover_queue = 1 THEN 1 ELSE 0 END) "
                        "FROM providers GROUP BY app_type ORDER BY app_type"
                    ).fetchall()
                    result["managed_apps"] = [
                        {
                            "app_type": str(row[0]),
                            "provider_count": int(row[1] or 0),
                            "current_count": int(row[2] or 0),
                            "failover_candidate_count": int(row[3] or 0),
                        }
                        for row in rows
                    ]

            if table_exists(connection, "proxy_config"):
                columns = table_columns(connection, "proxy_config")
                missing = sorted(SAFE_PROXY_COLUMNS - columns)
                if missing:
                    warnings.append("proxy_config safe-column contract changed")
                else:
                    rows = connection.execute(
                        "SELECT app_type, proxy_enabled, auto_failover_enabled, live_takeover_active "
                        "FROM proxy_config ORDER BY app_type"
                    ).fetchall()
                    result["proxy_apps"] = [
                        {
                            "app_type": str(row[0]),
                            "proxy_enabled": bool(row[1]),
                            "auto_failover_enabled": bool(row[2]),
                            "live_takeover_active": bool(row[3]),
                        }
                        for row in rows
                    ]

            for table, column, output_name in (
                ("skills", "enabled_codex", "codex_skill_count"),
                ("mcp_servers", "enabled_codex", "codex_mcp_count"),
            ):
                if table_exists(connection, table) and column in table_columns(connection, table):
                    row = connection.execute(
                        f'SELECT COUNT(*) FROM "{table}" WHERE "{column}" = 1'
                    ).fetchone()
                    result[output_name] = int(row[0] or 0)
        finally:
            connection.close()
    except Exception as exc:  # noqa: BLE001
        result["status"] = "degraded"
        result["reason"] = f"read-only database probe unavailable: {type(exc).__name__}"
        return result

    result["status"] = "available" if not warnings else "degraded"
    if warnings:
        result["warnings"] = warnings
    return result


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--cc-switch-root", default="")
    parser.add_argument("--skip-codex-probe", action="store_true")
    args = parser.parse_args()

    codex = probe_codex(args.skip_codex_probe)
    cc_switch = probe_cc_switch(args.cc_switch_root)
    statuses = {codex["status"], cc_switch["status"]}
    overall = "active"
    if "degraded" in statuses or "unavailable" in statuses:
        overall = "degraded"

    output = {
        "schema_version": 1,
        "status": overall,
        "model": "agent-runtime-source-snapshot",
        "generated_at": utc_now(),
        "sources": [codex, cc_switch],
        "compatibility": {
            "contract_version": 1,
            "probe_capabilities_not_version_range": True,
            "unknown_fields_tolerated": True,
            "native_codex_fallback": True,
            "active_run_binding_immutable": True,
        },
        "privacy": {
            "read_only": True,
            "credentials_read": False,
            "provider_payloads_read": False,
            "endpoint_urls_read": False,
            "request_logs_read": False,
            "selected_cc_switch_columns": sorted(SAFE_PROVIDER_COLUMNS | SAFE_PROXY_COLUMNS),
        },
        "authority": {
            "plan_only": True,
            "provider_switch_authorized": False,
            "credential_access_authorized": False,
            "agent_authority_derived_from_provider": False,
        },
    }
    print(json.dumps(output, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
