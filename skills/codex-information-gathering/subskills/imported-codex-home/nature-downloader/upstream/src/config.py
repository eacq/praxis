"""配置读写模块。

只读加载 school.json，校验后原子写入，备份仅按显式请求执行。
配置路径：~/.config/lit-dl/school.json
"""

from __future__ import annotations

import json
import os
import shutil
import tempfile
import re
from urllib.parse import parse_qsl, urlsplit, unquote
from datetime import datetime
from pathlib import Path
from typing import Any, Optional

try:
    import jsonschema  # type: ignore
except ImportError:
    jsonschema = None  # type: ignore

# 配置文件路径（支持环境变量覆盖，便于测试和多 profile）
CONFIG_DIR = Path(os.environ.get("LIT_DL_CONFIG_DIR", Path.home() / ".config" / "lit-dl"))
CONFIG_FILE = CONFIG_DIR / "school.json"

# schema 路径（相对于本文件）
SCHEMA_FILE = Path(__file__).resolve().parent.parent / "data" / "school.schema.json"


def load_schema() -> dict[str, Any]:
    """加载 JSON Schema。"""
    with open(SCHEMA_FILE, "r", encoding="utf-8") as f:
        return json.load(f)


def config_exists() -> bool:
    """配置文件是否存在。"""
    return CONFIG_FILE.exists()


def public_entry(value: str, *, callback: bool = False) -> str:
    """Accept a public library entry. Never echo rejected links or store callbacks."""
    invalid = "请使用不含凭据、票据和会话参数的公开资源入口"
    if not isinstance(value, str):
        raise ValueError(invalid)
    value = value.strip()
    if not value or re.search(r"[\s\\\x00-\x1f\x7f]", value):
        raise ValueError(invalid)
    url = value if "://" in value else "https://" + value
    try:
        parts = urlsplit(url)
        host = parts.hostname or ""
        port = parts.port
    except ValueError:
        raise ValueError(invalid) from None
    if (parts.scheme not in ("https", "http") or "." not in host or not host.strip(".")
            or not all(re.fullmatch(r"[\w-]+", part) for part in host.split("."))
            or parts.username is not None or port == 0 or parts.fragment
            or re.search(r"(?i)(?:;|/)(?:jsessionid|sessionid|token|ticket)[=/]", unquote(parts.path))):
        raise ValueError(invalid)
    for key, item in parse_qsl(parts.query, keep_blank_values=True):
        key = key.lower()
        if key == "service" and callback:
            public_entry(item)
        elif (key not in {"lang", "locale", "id", "db", "database", "page", "type", "resource", "source"}
              or not re.fullmatch(r"[\w.-]{1,80}", item)):
            raise ValueError(invalid)
    return url


def validate(config: dict[str, Any]) -> list[str]:
    """Validate the portable v1 contract. Use the optional schema when installed."""
    if not isinstance(config, dict):
        return ["配置应为 JSON 对象"]
    errors = []
    school, auth = config.get("school"), config.get("auth")
    libraries = config.get("libraries")
    if type(config.get("version")) is not int or config["version"] != 1:
        errors.append("version 需要为 1")
    if not isinstance(school, dict) or not isinstance(school.get("name"), str) or len(school["name"].strip()) < 2:
        errors.append("缺少有效的 school.name")
    if not isinstance(auth, dict) or auth.get("type") not in ("cas", "jaccount", "uis", "ustp", "sso", "custom"):
        errors.append("无效的 auth.type")
    if not isinstance(auth, dict) or not isinstance(auth.get("sso_domain"), str) or not auth["sso_domain"].strip():
        errors.append("缺少 auth.sso_domain")
    if not isinstance(libraries, list) or not libraries or not all(isinstance(v, str) and v.strip() for v in libraries):
        errors.append("libraries 需要为非空字符串列表")
    if not isinstance(config.get("discovery", {}), dict) or not isinstance(config.get("proxy", {}), dict):
        errors.append("无效的 discovery 或 proxy")
    if not errors:
        try:
            host = auth["sso_domain"]
            if urlsplit(public_entry(host)).hostname != host.lower():
                raise ValueError
            for link in (auth.get("carsi_entry"), config.get("proxy", {}).get("ezproxy_url"),
                         *(x for k, x in config.get("discovery", {}).items() if k.endswith("_url"))):
                if link is not None and link != "":
                    public_entry(link)
        except ValueError:
            errors.append("需要有效的认证域名和公开资源入口")
    if not errors and jsonschema is not None and SCHEMA_FILE.is_file():
        try:
            jsonschema.validate(instance=config, schema=load_schema())
        except jsonschema.ValidationError:
            errors.append("配置未通过可选 schema 校验")
        except jsonschema.SchemaError:
            errors.append("可选 schema 结构错误")
    return errors


def load_config() -> Optional[dict[str, Any]]:
    """Read only. Absence, malformed content and access errors are distinct."""
    try:
        with CONFIG_FILE.open("r", encoding="utf-8-sig") as stream:
            value = json.load(stream)
    except FileNotFoundError:
        return None
    except (json.JSONDecodeError, UnicodeDecodeError):
        raise ValueError("配置内容损坏，原文件未更改") from None
    if not isinstance(value, dict):
        raise ValueError("配置应为 JSON 对象，原文件未更改")
    return value


def profile_revision() -> tuple[int, ...]:
    """Snapshot metadata only. An absent file is distinct from a new profile."""
    try:
        stat = CONFIG_FILE.lstat()
    except FileNotFoundError:
        return ()
    return stat.st_dev, stat.st_ino, stat.st_size, stat.st_mtime_ns


def save_config(config: dict[str, Any], *, expected_revision: Optional[tuple[int, ...]] = None) -> Path:
    """Persist a verified configuration only on a requested save."""
    errors = validate(config)
    if errors:
        raise ValueError("配置校验失败：" + "；".join(errors))
    if CONFIG_FILE.is_symlink():
        raise ValueError("配置不能指向符号链接")
    revision = profile_revision()
    if expected_revision is not None and expected_revision != revision:
        raise ValueError("配置在预览期间有改动，拒绝覆盖")
    previous = load_config()
    if previous is not None and validate(previous):
        raise ValueError("现存配置未通过校验，拒绝覆盖")
    doc = dict(config, school=dict(config["school"]))
    if not doc["school"].get("configured_at"):
        doc["school"]["configured_at"] = datetime.now().isoformat()
    payload = json.dumps(doc, ensure_ascii=False, indent=2, allow_nan=False)
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    tmp = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=CONFIG_DIR,
                                         prefix=".school-", suffix=".tmp", delete=False) as stream:
            tmp = Path(stream.name)
            stream.write(payload)
            stream.flush()
            os.fsync(stream.fileno())
        os.chmod(tmp, 0o600)
        if load_config() != previous or profile_revision() != revision:
            raise ValueError("配置在保存期间有改动，拒绝覆盖")
        os.replace(tmp, CONFIG_FILE)
    finally:
        if tmp is not None:
            tmp.unlink(missing_ok=True)
    return CONFIG_FILE


def backup_config() -> Optional[Path]:
    """备份当前配置文件，返回备份路径。文件不存在返回 None。"""
    if not CONFIG_FILE.exists():
        return None
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    backup = CONFIG_FILE.with_suffix(f".json.{timestamp}.bak")
    shutil.copy2(CONFIG_FILE, backup)
    return backup


def delete_config() -> bool:
    """删除配置文件（用于重新配置）。返回是否删除成功。"""
    if CONFIG_FILE.exists():
        backup_config()
        CONFIG_FILE.unlink()
        return True
    return False


def get_school_name() -> Optional[str]:
    """快捷获取学校名称。未配置返回 None。"""
    cfg = load_config()
    if cfg is None:
        return None
    return cfg.get("school", {}).get("name")


def get_auth_info() -> Optional[dict[str, Any]]:
    """快捷获取认证信息。未配置返回 None。"""
    cfg = load_config()
    if cfg is None:
        return None
    return cfg.get("auth")


if __name__ == "__main__":
    try:
        value = load_config()
        print("尚未配置" if value is None else ("配置校验失败" if validate(value) else "配置校验通过"))
    except (OSError, ValueError):
        raise SystemExit("配置无法读取，原文件未更改")
