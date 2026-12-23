"""A reused request name must execute again in Plasma's real engine."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]

QML = '''import QtQuick
import QtTest
TestCase {
    id: testCase
    name: "RequestNameReuse"
    function i18n(text) { return text; }
    Component { id: observation; QtObject { property var versions: [] } }
    function load(name) {
        var factory = Qt.createComponent("CONTROLLERS/" + name + ".qml");
        if (factory.status === Component.Error && /module "org\\.kde\\.[^"]+" is not installed/.test(factory.errorString()))
            skip("Request name reuse needs the optional KDE QML modules");
        compare(factory.status, Component.Ready, factory.errorString());
        return factory;
    }
    function test_usageController() {
        var observed = createTemporaryObject(observation, testCase);
        var subject = createTemporaryObject(load("UsageController"), testCase,
            {commandPath: "HELPER", provider: "claude", refreshIntervalSec: 0});
        subject.snapshotReceived.connect(function(items) { observed.versions = observed.versions.concat(items[0].version); });
        for (var run = 1; run <= 3; run++) {
            tryVerify(function() { return observed.versions.length === run; }, 5000);
            wait(700);
            if (run < 3) subject.refresh(false);
        }
        compare(observed.versions, ["1", "2", "3"]);
    }
    function test_cliProcess() {
        var observed = createTemporaryObject(observation, testCase);
        var subject = createTemporaryObject(load("CliProcess"), testCase);
        subject.completed.connect(function(context, stdoutText) {
            observed.versions = observed.versions.concat(JSON.parse(stdoutText).version);
        });
        for (var run = 1; run <= 3; run++) {
            verify(subject.start("'HELPER' process", null, 500));
            tryVerify(function() { return observed.versions.length === run; }, 5000);
            wait(700);
        }
        compare(observed.versions, ["1", "2", "3"]);
    }
}
'''

HELPER = '''#!/usr/bin/env python3
import json
import os
from pathlib import Path
import sys

log = Path(__file__).with_suffix(".process" if "process" in sys.argv else ".usage")
with log.open("a") as names:
    names.write(json.dumps([os.environ["CODEXBAR_PLASMA_RUN"], os.environ["CODEXBAR_PLASMA_REQUEST"]]) + "\\n")
version = str(len(log.read_text().splitlines()))
print(json.dumps(dict(provider="claude", version=version, usage=dict(primary=dict(usedPercent=0)))))
'''


def replace_once(path, before, after):
    text = path.read_text()
    if text.count(before) != 1:
        raise AssertionError(f"Expected one {before!r} in {path.name}")
    path.write_text(text.replace(before, after))


class RequestNameReuseTests(unittest.TestCase):
    def test_reused_names_execute_each_request(self):
        with tempfile.TemporaryDirectory(prefix="codexbar-name-reuse-") as directory:
            path = Path(directory)
            ui = path / "ui"
            shutil.copytree(ROOT / "contents/ui", ui)
            # Production waits minutes before reuse; shorten only the clocks.
            replace_once(ui / "CommandLedger.js", "var runSlotReuseDelayMs = 300000", "var runSlotReuseDelayMs = 0")
            replace_once(ui / "controllers/UsageController.qml", "defaultCommandTimeoutMs: 120000",
                         "defaultCommandTimeoutMs: 500")
            helper = path / "helper"
            helper.write_text(HELPER)
            helper.chmod(0o700)
            fixture = path / "tst_reuse.qml"
            fixture.write_text(QML.replace("CONTROLLERS", (ui / "controllers").as_uri()).replace("HELPER", str(helper)))
            result = subprocess.run(
                [os.environ.get("QMLTESTRUNNER", "/usr/lib/qt6/bin/qmltestrunner"), "-input", str(fixture)],
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"},
                capture_output=True, text=True, timeout=40)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            if "SKIP" in output:
                if os.environ.get("QML_TEST_REQUIRE_NO_SKIPS") == "1":
                    self.fail(output)
                self.skipTest("KDE QML modules unavailable")
            for kind in ("usage", "process"):
                names = [json.loads(line) for line in helper.with_suffix("." + kind).read_text().splitlines()]
                self.assertEqual(len(names), 3, names)
                self.assertEqual({name[0] for name in names}, {"1"}, names)
                self.assertEqual(len({name[1] for name in names}), 1, names)


if __name__ == "__main__":
    unittest.main()
