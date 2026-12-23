#!/usr/bin/env python3
"""Build the AI Quota package from the validated base archive."""

import hashlib
import json
from pathlib import Path
import re
import zipfile

from compile_translations import compile_catalogs

ROOT = Path(__file__).resolve().parent.parent
APPLET_ID = "app.codexbar.taskbarquota"
WEBSITE = "https://github.com/svcraftlab/plasma-ai-quota"


def replace_once(text, before, after):
    if text.count(before) != 1:
        raise ValueError(f"Expected one build adapter: {before!r}")
    return text.replace(before, after, 1)


def adapt(path, data):
    if path == "metadata.json":
        metadata = json.loads(data)
        plugin = metadata["KPlugin"]
        plugin["Id"] = APPLET_ID
        plugin["Name"] = "AI Quota"
        plugin["Website"] = WEBSITE
        plugin["Description"] = "Codex and optional Claude quotas in a compact dual-bar panel."
        for key in list(plugin):
            if key.startswith("Description[") or key.startswith("Name["):
                del plugin[key]
        return (json.dumps(metadata, indent=2) + "\n").encode()
    if path == "contents/ui/main.qml":
        text = data.decode()
        text = replace_once(text, 'Plasmoid.title: "CodexBar"', 'Plasmoid.title: "AI Quota"')
        text = replace_once(text, 'compactRepresentation: Components.CompactRepresentation {\n        applet: root',
                            'compactRepresentation: Components.TaskbarQuotaCompact {\n        applet: root\n'
                            '        barWidth: TaskbarQuota.dimension(Plasmoid.configuration.taskbarQuotaBarWidth, 112, 24, 320)\n'
                            '        barHeight: TaskbarQuota.dimension(Plasmoid.configuration.taskbarQuotaBarHeight, 10, 4, 20)\n'
                            '        showPercentages: Plasmoid.configuration.taskbarQuotaShowPercentages !== false\n'
                            '        showClaude: Plasmoid.configuration.taskbarQuotaShowClaude === true')
        text = replace_once(text, 'property string provider: (Plasmoid.configuration.provider || "").trim()',
                            'property string provider: Plasmoid.configuration.taskbarQuotaShowClaude === true ? "" : (Plasmoid.configuration.provider || "codex").trim()')
        text = 'import "TaskbarQuota.js" as TaskbarQuota\n' + text
        text = replace_once(text, 'updateChecksEnabled: Plasmoid.configuration.updateChecksEnabled !== false', 'updateChecksEnabled: false')
        text = replace_once(text, 'autoUpdateEnabled: Plasmoid.configuration.autoUpdateEnabled === true', 'autoUpdateEnabled: false')
        return text.encode()
    if path == "contents/ui/controllers/WidgetUpdateController.qml":
        # All manual and scheduled update paths enter checkForWidgetUpdate. The original
        # updater targets app.codexbar.plasma, so it must never run in this variant.
        return replace_once(data.decode(), 'function checkForWidgetUpdate(forceCheck, manualMode) {',
                            'function checkForWidgetUpdate(forceCheck, manualMode) {\n'
                            '            return; // Local variant: install its own package.').encode()
    if path == "contents/ui/configGeneral.qml":
        text = data.decode()
        for key in ("updateChecksEnabled", "autoUpdateEnabled", "usageBarsShowUsed", "enableNotifications"):
            text = text.replace(f'cfg_{key}Default: true', f'cfg_{key}Default: false')
        text = text.replace('cfg_providerDefault: ""', 'cfg_providerDefault: "codex"')
        text = text.replace('id: updateChecksEnabledCheck', 'id: updateChecksEnabledCheck\n            enabled: false')
        text = text.replace('objectName: "checkWidgetUpdateButton"', 'objectName: "checkWidgetUpdateButton"\n                visible: false')
        text = replace_once(text, 'visible: page.widgetUpdateAvailableVersion.length > 0', 'visible: false')
        declarations = """    property int cfg_taskbarQuotaBarWidth: 112
    property int cfg_taskbarQuotaBarWidthDefault: 112
    property int cfg_taskbarQuotaBarHeight: 10
    property int cfg_taskbarQuotaBarHeightDefault: 10
    property bool cfg_taskbarQuotaShowClaude: false
    property bool cfg_taskbarQuotaShowClaudeDefault: false
    property bool cfg_taskbarQuotaShowPercentages: true
    property bool cfg_taskbarQuotaShowPercentagesDefault: true
"""
        text = replace_once(text, '    id: page', '    id: page\n' + declarations)
        reset = """        cfg_taskbarQuotaBarWidth = cfg_taskbarQuotaBarWidthDefault
        cfg_taskbarQuotaBarHeight = cfg_taskbarQuotaBarHeightDefault
        cfg_taskbarQuotaShowClaude = cfg_taskbarQuotaShowClaudeDefault
        cfg_taskbarQuotaShowPercentages = cfg_taskbarQuotaShowPercentagesDefault
"""
        text = replace_once(text, '    function restoreUserDefaults() {',
                            '    function restoreUserDefaults() {\n' + reset)
        text = replace_once(text, '        var pairs = [', '        var pairs = [\n'
                            '            [cfg_taskbarQuotaShowClaude, cfg_taskbarQuotaShowClaudeDefault],\n'
                            '            [cfg_taskbarQuotaBarWidth, cfg_taskbarQuotaBarWidthDefault],\n'
                            '            [cfg_taskbarQuotaBarHeight, cfg_taskbarQuotaBarHeightDefault],\n'
                            '            [cfg_taskbarQuotaShowPercentages, cfg_taskbarQuotaShowPercentagesDefault],')
        return text.encode()
    if path == "contents/ui/configPopup.qml":
        return data.decode().replace('cfg_usageBarsShowUsedDefault: true', 'cfg_usageBarsShowUsedDefault: false').encode()
    if path == "contents/config/config.qml":
        return replace_once(data.decode(), 'source: "configPanel.qml"', 'source: "configTaskbarQuota.qml"').encode()
    if path == "contents/config/main.xml":
        text = data.decode()
        defaults = {"provider": "codex", "usageBarsShowUsed": "false", "updateChecksEnabled": "false",
                    "autoUpdateEnabled": "false", "cliUpdateChecksEnabled": "false", "enableNotifications": "false"}
        for key, value in defaults.items():
            text, count = re.subn(r'(<entry name="' + key + r'"[^>]*>.*?<default>).*?(</default>)',
                                  lambda match: match[1] + value + match[2], text, count=1, flags=re.S)
            if count != 1:
                raise ValueError(f"Missing variant default: {key}")
        entries = '''    <entry name="taskbarQuotaBarWidth" type="Int">
      <default>112</default><min>24</min><max>320</max>
    </entry>
    <entry name="taskbarQuotaBarHeight" type="Int">
      <default>10</default><min>4</min><max>20</max>
    </entry>
    <entry name="taskbarQuotaShowClaude" type="Bool"><default>false</default></entry>
    <entry name="taskbarQuotaShowPercentages" type="Bool"><default>true</default></entry>
'''
        return replace_once(text, '  </group>', entries + '  </group>').encode()
    return data


def main():
    output = ROOT / "dist/plasma-ai-quota.plasmoid"
    locale_dir = ROOT / "dist/taskbarquota-locale"
    compile_catalogs(locale_dir, applet_id=APPLET_ID)
    with zipfile.ZipFile(ROOT / "dist/codexbar-plasma.plasmoid") as source:
        with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as target:
            for entry in source.infolist():
                if not entry.is_dir() and not entry.filename.startswith("contents/locale/"):
                    target.writestr(entry, adapt(entry.filename, source.read(entry)))
            for catalog in sorted(locale_dir.rglob("*.mo")):
                target.write(catalog, "contents/locale/" + catalog.relative_to(locale_dir).as_posix())
    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    output.with_suffix(output.suffix + ".sha256").write_text(f"{digest}  {output.name}\n")
    print(f"Built {output} ({APPLET_ID})")


if __name__ == "__main__":
    main()
