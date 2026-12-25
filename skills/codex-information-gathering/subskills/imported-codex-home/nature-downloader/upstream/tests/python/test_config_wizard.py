import importlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "src"
SCRIPT = ROOT / "scripts" / "configure_school.py"


class ConfigWizardTest(unittest.TestCase):
    def test_start_asks_for_library_resource_url_first(self):
        sys.path.insert(0, str(SRC))
        try:
            wizard = importlib.import_module("wizard")
            wizard = importlib.reload(wizard)
            prompt = wizard.Wizard().start()
        finally:
            if str(SRC) in sys.path:
                sys.path.remove(str(SRC))

        self.assertIn("图书馆", prompt)
        self.assertIn("资源", prompt)
        self.assertIn("链接", prompt)
        self.assertNotIn("请问你所在的学校或单位是", prompt)

    def test_infer_whu_metaersp_portal_from_resource_url(self):
        sys.path.insert(0, str(SRC))
        try:
            wizard = importlib.import_module("wizard")
            wizard = importlib.reload(wizard)
            result = wizard.infer_access_from_url("https://whu.metaersp.cn/personalIndex")
        finally:
            if str(SRC) in sys.path:
                sys.path.remove(str(SRC))

        self.assertEqual(result["entry_type"], "resource_portal")
        self.assertEqual(result["auth_type"], "cas")
        self.assertEqual(result["sso_domain"], "cas.whu.edu.cn")
        self.assertEqual(result["resource_entry"], "https://whu.metaersp.cn/personalIndex")
        self.assertEqual(result["institution_hint"], "whu")

    def test_infer_cas_login_service_callback_from_resource_url(self):
        sys.path.insert(0, str(SRC))
        try:
            wizard = importlib.import_module("wizard")
            wizard = importlib.reload(wizard)
            result = wizard.infer_access_from_url(
                "https://cas.whu.edu.cn/authserver/login?service=http%3A%2F%2Fuas.metaauth.com%2Fcasservice%2Fwhu%2FserviceValidate"
            )
        finally:
            if str(SRC) in sys.path:
                sys.path.remove(str(SRC))

        self.assertEqual(result["entry_type"], "cas_login")
        self.assertEqual(result["auth_type"], "cas")
        self.assertEqual(result["sso_domain"], "cas.whu.edu.cn")
        self.assertEqual(result["service_host"], "uas.metaauth.com")
        self.assertEqual(result["institution_hint"], "whu")

    def test_resource_url_flow_can_save_schema_valid_config(self):
        with tempfile.TemporaryDirectory() as tmp:
            old_env = os.environ.copy()
            os.environ["LIT_DL_CONFIG_DIR"] = tmp
            sys.path.insert(0, str(SRC))
            try:
                config = importlib.import_module("config")
                wizard = importlib.import_module("wizard")
                config = importlib.reload(config)
                wizard = importlib.reload(wizard)
                w = wizard.Wizard()
                w.handle_step1("https://whu.metaersp.cn/personalIndex")
                result = w.handle_step7("1")

                self.assertEqual(result["next"], "done")
                saved = Path(result["data"]["path"])
                data = json.loads(saved.read_text(encoding="utf-8"))
                self.assertEqual(data["school"]["source"], "resource_url")
                self.assertEqual(data["auth"]["sso_domain"], "cas.whu.edu.cn")
                self.assertEqual(data["discovery"]["resource_portal_url"], "https://whu.metaersp.cn/personalIndex")
            finally:
                if str(SRC) in sys.path:
                    sys.path.remove(str(SRC))
                os.environ.clear()
                os.environ.update(old_env)

    def test_preset_configuration_uses_temp_config_dir(self):
        with tempfile.TemporaryDirectory() as tmp:
            old_env = os.environ.copy()
            os.environ["LIT_DL_CONFIG_DIR"] = tmp
            sys.path.insert(0, str(SRC))
            try:
                config = importlib.import_module("config")
                wizard = importlib.import_module("wizard")
                config = importlib.reload(config)
                wizard = importlib.reload(wizard)

                if (ROOT / "data" / "schools.yaml").is_file():
                    result = wizard.Wizard().configure_from_preset("交大")
                else:
                    fixture = {"name": "上海交通大学", "libraries": ["test"], "auth": {
                        "type": "jaccount", "sso_domain": "jaccount.sjtu.edu.cn",
                        "carsi_entry": "https://jaccount.sjtu.edu.cn/"}}
                    with patch.object(wizard, "match_school", return_value=fixture):
                        result = wizard.Wizard().configure_from_preset("交大")
                saved = Path(result["path"])

                self.assertEqual(saved.parent, Path(tmp))
                self.assertTrue(saved.exists())
                if os.name == "posix":
                    self.assertEqual(saved.stat().st_mode & 0o777, 0o600)
                data = json.loads(saved.read_text(encoding="utf-8"))
                self.assertEqual(data["school"]["name"], "上海交通大学")
                self.assertEqual(data["auth"]["sso_domain"], "jaccount.sjtu.edu.cn")
                self.assertEqual(data["auth"]["carsi_entry"], "https://jaccount.sjtu.edu.cn/")
            finally:
                if str(SRC) in sys.path:
                    sys.path.remove(str(SRC))
                os.environ.clear()
                os.environ.update(old_env)

    def test_sjtu_preset_does_not_use_parameterless_oauth_login(self):
        sys.path.insert(0, str(SRC))
        try:
            schools_loader = importlib.import_module("schools_loader")
            schools_loader = importlib.reload(schools_loader)
            preset = schools_loader.match_school("上海交通大学")
        finally:
            if str(SRC) in sys.path:
                sys.path.remove(str(SRC))

        if not schools_loader.SCHOOLS_FILE.is_file():
            self.assertIsNone(preset)
            self.assertEqual(schools_loader.list_school_names(), [])
            return
        self.assertIsNotNone(preset)
        self.assertNotEqual(preset["auth"]["carsi_entry"], "https://jaccount.sjtu.edu.cn/oauth2/login")

    def test_cli_show_reports_missing_config(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = os.environ.copy()
            env["LIT_DL_CONFIG_DIR"] = tmp
            result = subprocess.run(
                [sys.executable, str(SCRIPT), "show"],
                cwd=ROOT,
                env=env,
                text=True,
                capture_output=True,
            )

        self.assertEqual(result.returncode, 2)
        self.assertIn("尚未配置", result.stdout)

    def test_cli_url_configures_from_resource_entry(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = os.environ.copy()
            env["LIT_DL_CONFIG_DIR"] = tmp
            result = subprocess.run(
                [sys.executable, str(SCRIPT), "url", "https://whu.metaersp.cn/personalIndex"],
                cwd=ROOT,
                env=env,
                text=True,
                capture_output=True,
            )

        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads(result.stdout)
        self.assertTrue(data["ok"])
        self.assertEqual(data["entry_type"], "resource_portal")
        self.assertEqual(data["sso_domain"], "cas.whu.edu.cn")

    def test_cli_infer_does_not_save_config(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = os.environ.copy()
            env["LIT_DL_CONFIG_DIR"] = tmp
            result = subprocess.run(
                [sys.executable, str(SCRIPT), "infer", "https://whu.metaersp.cn/personalIndex"],
                cwd=ROOT,
                env=env,
                text=True,
                capture_output=True,
            )

            self.assertFalse((Path(tmp) / "school.json").exists())

        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads(result.stdout)
        self.assertEqual(data["entry_type"], "resource_portal")

    def test_cli_cnki_url_updates_existing_config(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = os.environ.copy()
            env["LIT_DL_CONFIG_DIR"] = tmp
            initial = (["preset", "交大"] if (ROOT / "data" / "schools.yaml").is_file()
                       else ["url", "https://library.example.invalid/catalog"])
            preset = subprocess.run(
                [sys.executable, str(SCRIPT), *initial],
                cwd=ROOT,
                env=env,
                text=True,
                capture_output=True,
            )
            self.assertEqual(preset.returncode, 0, preset.stderr)

            result = subprocess.run(
                [sys.executable, str(SCRIPT), "cnki-url", "https://kns.cnki.net/kns8s/defaultresult/index"],
                cwd=ROOT,
                env=env,
                text=True,
                capture_output=True,
            )

            self.assertEqual(result.returncode, 0, result.stderr)
            data = json.loads(result.stdout)
            self.assertTrue(data["ok"])
            saved = json.loads((Path(tmp) / "school.json").read_text(encoding="utf-8"))
            self.assertEqual(saved["discovery"]["cnki_url"], "https://kns.cnki.net/kns8s/defaultresult/index")


class ProfileSafetyTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.env = patch.dict(os.environ, LIT_DL_CONFIG_DIR=folder.name)
        self.env.start()
        self.addCleanup(self.env.stop)
        with patch.object(sys, "path", [str(SRC), *sys.path]):
            self.config, self.health, self.wizard = (
                importlib.reload(importlib.import_module(name))
                for name in ("config", "health_check", "wizard")
            )
        self.profile = self.folder / "school.json"
        self.url = "https://library.example.invalid/entry"
        self.assertEqual(self.config.CONFIG_FILE, self.profile)

    def invoke(self, *args):
        return subprocess.run([sys.executable, "-B", "-X", "utf8", str(SCRIPT), *args],
                              capture_output=True, encoding="utf8", cwd=ROOT)

    def test_invalid_profile_survives_show_and_save(self):
        for raw in (b"{broken", b"[]", b"{}", b"\xff"):
            self.profile.write_bytes(raw)
            for args in (["show"], ["url", self.url]):
                result = self.invoke(*args)
                self.assertEqual(result.returncode, 1)
                self.assertFalse(json.loads(result.stdout)["ok"])
                self.assertNotIn("Traceback", result.stderr)
                self.assertEqual(self.profile.read_bytes(), raw)

    def test_read_only_status_hides_profile(self):
        self.wizard.Wizard().configure_from_resource_url(self.url)
        original = self.profile.read_bytes()
        for args in (["show"], ["infer", self.url]):
            result = self.invoke(*args)
            self.assertEqual(result.returncode, 0)
            self.assertNotIn("example.invalid", result.stdout + result.stderr)
            self.assertNotIn(str(self.folder), result.stdout + result.stderr)
            self.assertEqual(self.profile.read_bytes(), original)
        self.assertEqual(list(self.folder.iterdir()), [self.profile])

    def test_non_public_url_never_echoed_or_saved(self):
        for link in ("https" + "://test:marker@example.invalid", self.url + "?ticket=marker",
                     self.url + "#marker", self.url + "?service=https%3A%2F%2Fx.invalid%2F%3Ftoken%3Dmarker",
                     "file:///marker", "https://", "https://host.invalid:marker/"):
            for command in ("infer", "url"):
                result = self.invoke(command, link)
                self.assertEqual(result.returncode, 1, command)
                self.assertNotIn("marker", result.stdout + result.stderr)
                self.assertFalse(self.profile.exists())

    def test_preview_restart_and_explicit_save(self):
        self.wizard.Wizard().configure_from_resource_url(self.url)
        original = self.profile.read_bytes()
        self.health.CACHE_FILE.write_bytes(b"{}")
        w = self.wizard.Wizard()
        with patch.object(self.health, "validate_sso_domain", return_value=(True, "ok")), \
             patch.object(self.health, "validate_carsi_entry", return_value=(True, "ok")):
            for answer in ("2", "1"):
                self.assertEqual(w.handle("https://next.example.invalid/resources")["next"], "step4")
                self.assertEqual(w.handle("1")["next"], "step6")
                self.assertEqual(w.handle("")["next"], "step7")
                self.assertEqual(w.handle("")["next"], "step7")
                self.assertEqual(self.profile.read_bytes(), original)
                self.assertEqual(self.health.CACHE_FILE.read_bytes(), b"{}")
                state = w.handle(answer)["next"]
                if answer == "2":
                    self.assertEqual(state, "step1")
                    self.assertEqual(self.profile.read_bytes(), original)
                else:
                    self.assertEqual(state, "done")
                    self.assertIn(b"next.example.invalid", self.profile.read_bytes())

    def test_database_selection_does_not_store_menu_numbers(self):
        w = self.wizard.Wizard()
        w.handle(self.url)
        self.assertEqual(w.handle("2")["next"], "retry")
        self.assertEqual(w.handle("Web of Science，IEEE Xplore")["next"], "step6")
        self.assertEqual(w.data["libraries"], ["Web of Science", "IEEE Xplore"])
        w = self.wizard.Wizard()
        w.handle(self.url)
        self.assertEqual(w.handle("3")["next"], "step1")
        self.assertFalse(w.data)
        self.assertFalse(self.profile.exists())

    def test_atomic_replace_error_does_not_lose_existing_file(self):
        w = self.wizard.Wizard()
        w.configure_from_resource_url(self.url)
        original = self.profile.read_bytes()
        with patch.object(self.config.os, "replace", side_effect=OSError("test only")):
            with self.assertRaises(OSError):
                w.configure_from_resource_url("https://new.example.invalid/")
        self.assertEqual(self.profile.read_bytes(), original)
        self.assertEqual(list(self.folder.iterdir()), [self.profile])

    def test_conflicting_update_between_preview_and_confirmation(self):
        draft = self.wizard.Wizard()
        draft.handle(self.url)
        self.wizard.Wizard().configure_from_resource_url("https://other.example.invalid/")
        newer = self.profile.read_bytes()
        self.assertEqual(draft.handle_step7("1")["next"], "retry")
        self.assertEqual(self.profile.read_bytes(), newer)

    def test_only_matching_health_result_is_reused(self):
        w = self.wizard.Wizard()
        w.configure_from_resource_url(self.url)
        with patch.object(self.health, "validate_sso_domain", return_value=(True, "ok")) as check, \
             patch.object(self.health, "validate_carsi_entry", return_value=(True, "ok")):
            self.assertFalse(self.health.health_check()["cached"])
            self.assertTrue(self.health.health_check()["cached"])
            w.configure_from_resource_url("https://another.example.invalid/")
            self.assertFalse(self.health.health_check()["cached"])
            self.assertEqual(check.call_count, 2)

    def test_preset_availability_is_explicit(self):
        if (ROOT / "data" / "schools.yaml").is_file():
            self.assertEqual(self.invoke("list").returncode, 0)
        else:
            for args in (["list"], ["preset", "Test"]):
                result = self.invoke(*args)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(json.loads(result.stdout)["error"], "presets_unavailable")
            self.assertFalse(self.profile.exists())


if __name__ == "__main__":
    unittest.main()
