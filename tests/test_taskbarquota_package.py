"""The local panel variant preserves the backend and isolates package updates."""

import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path
import sys
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
SPEC = importlib.util.spec_from_file_location("taskbarquota_build", ROOT / "scripts/build-taskbarquota.py")
BUILD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(BUILD)


class TaskbarQuotaPackageTests(unittest.TestCase):
    def adapt(self, path):
        return BUILD.adapt(path, (ROOT / path).read_bytes()).decode()

    def test_identity_and_backend_preservation(self):
        original = json.loads((ROOT / "metadata.json").read_text())
        variant = json.loads(self.adapt("metadata.json"))
        self.assertEqual(original["KPlugin"]["Id"], "app.codexbar.plasma")
        self.assertEqual(variant["KPlugin"]["Id"], "app.codexbar.taskbarquota")
        self.assertEqual(original["KPlugin"]["Website"], "https://github.com/Lucenx9/codexbar-plasma")
        self.assertEqual(variant["KPlugin"]["Website"], "https://github.com/svcraftlab/plasma-ai-quota")
        for path in ("contents/ui/controllers/UsageController.qml",
                     "contents/ui/controllers/AccountsController.qml",
                     "contents/ui/components/FullRepresentation.qml"):
            self.assertEqual(self.adapt(path), (ROOT / path).read_text())
        self.assertIn("Components.TaskbarQuotaCompact", self.adapt("contents/ui/main.qml"))
        self.assertIn('source: "configTaskbarQuota.qml"', self.adapt("contents/config/config.qml"))

    def test_variant_defaults_and_reset(self):
        schema = ET.fromstring(self.adapt("contents/config/main.xml"))
        namespace = {"k": "http://www.kde.org/standards/kcfg/1.0"}
        entries = {entry.attrib["name"]: entry.find("k:default", namespace).text
                   for entry in schema.findall(".//k:entry", namespace)}
        for key, value in {"provider": "codex", "usageBarsShowUsed": "false",
                           "updateChecksEnabled": "false", "autoUpdateEnabled": "false",
                           "taskbarQuotaBarWidth": "112", "taskbarQuotaBarHeight": "10",
                           "taskbarQuotaShowPercentages": "true", "taskbarQuotaShowClaude": "false"}.items():
            self.assertEqual(entries[key], value)
        general = self.adapt("contents/ui/configGeneral.qml")
        for key in ("taskbarQuotaBarWidth", "taskbarQuotaBarHeight", "taskbarQuotaShowPercentages", "taskbarQuotaShowClaude"):
            self.assertIn(f"cfg_{key} = cfg_{key}Default", general)
        self.assertIn('cfg_providerDefault: "codex"', general)
        self.assertIn('cfg_usageBarsShowUsedDefault: false', general)

    def test_widget_updates_cannot_target_original(self):
        controller = self.adapt("contents/ui/controllers/WidgetUpdateController.qml")
        self.assertRegex(controller, r"function checkForWidgetUpdate\([^)]*\)\s*\{\s*return;")
        main = self.adapt("contents/ui/main.qml")
        self.assertIn("updateChecksEnabled: false", main)
        self.assertIn("autoUpdateEnabled: false", main)

    def test_general_page_compiles_after_packaging(self):
        with tempfile.TemporaryDirectory(prefix="taskbarquota-settings-") as temporary:
            directory = Path(temporary)
            ui = directory / "ui"
            shutil.copytree(ROOT / "contents/ui", ui)
            (ui / "configGeneral.qml").write_text(self.adapt("contents/ui/configGeneral.qml"))
            fixture = directory / "tst_general.qml"
            fixture.write_text('''import QtQuick
import QtTest
TestCase {
    name: "PackagedGeneral"
    function test_pageLoads() {
        var page = Qt.createComponent(PAGE_URL);
        compare(page.status, Component.Ready, page.errorString());
    }
}
'''.replace("PAGE_URL", json.dumps((ui / "configGeneral.qml").as_uri())))
            result = subprocess.run(
                [os.environ.get("QMLTESTRUNNER", "/usr/lib/qt6/bin/qmltestrunner"),
                 "-input", str(fixture)],
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"},
                capture_output=True, text=True, timeout=30,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_changed_build_anchor_is_rejected(self):
        with self.assertRaises(ValueError):
            BUILD.adapt("contents/ui/main.qml", b"changed source")


if __name__ == "__main__":
    unittest.main()
