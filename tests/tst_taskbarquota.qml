import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import "../contents/ui/TaskbarQuota.js" as TaskbarQuota
import "../contents/ui/ProviderIdentity.js" as ProviderIdentity
import "../contents/ui/components" as Components

TestCase {
    id: testCase
    name: "TaskbarQuota"
    when: windowShown
    width: 460
    height: 90
    visible: true

    function i18n(text, value, second) {
        var result = value === undefined ? text : text.replace("%1", value);
        return second === undefined ? result : result.replace("%2", second);
    }
    function i18np(one, many, count) { return (count === 1 ? one : many).replace("%1", count); }

    Components.UsageWindowText { id: resetTextPresenter }

    QtObject {
        id: mockApplet
        property var providers: []
        property bool usageBarsShowUsed: false
        property bool expanded: false
        property string opened: ""
        property double panelClockMs: Date.UTC(2026, 10, 19, 12)
        function providerIconSource(provider) { return Qt.resolvedUrl("../contents/icons/providers/codex.svg"); }
        function providerColor(provider) {
            var channels = ProviderIdentity.providerBrandColorChannels(provider);
            return Qt.rgba(channels[0], channels[1], channels[2], 1);
        }
        function withAlpha(color, alpha) { return Qt.rgba(color.r, color.g, color.b, alpha); }
        function panelToolTipText() { return "5 hours: 91% left; weekly: 83% left"; }
        function openProviderFromPanel(provider) { opened = provider; return providers.length > 0; }
        function resetText(value, absolute) { return resetTextPresenter.resetText(value, panelClockMs, absolute); }
    }

    Component { id: panelComponent; Components.TaskbarQuotaProvider { applet: mockApplet } }

    function fixture() {
        return [{provider: "codex", rows: [
            {lane: "secondary", hasPercent: true, usedPercent: 17, resetsAt: "2026-11-24T23:30:00Z"},
            {lane: "primary", hasPercent: true, usedPercent: 9, resetsAt: "2026-11-19T14:37:00Z"}
        ]}];
    }

    function init() {
        mockApplet.providers = fixture();
        mockApplet.usageBarsShowUsed = false;
        mockApplet.opened = "";
        mockApplet.expanded = false;
        mockApplet.panelClockMs = Date.UTC(2026, 10, 19, 12);
    }

    function test_fixedLanesAndUnknown() {
        compare(TaskbarQuota.windows(fixture(), false).map(function(w) { return w.percent; }), [91, 83]);
        compare(TaskbarQuota.windows(fixture(), true).map(function(w) { return w.percent; }), [9, 17]);
        for (var invalid of [null, {}, [], [{provider: "claude", rows: fixture()[0].rows}]]) {
            compare(TaskbarQuota.windows(invalid, false).map(function(w) { return w.known; }), [false, false]);
        }
        var data = fixture();
        data[0].rows.splice(1, 1);
        var result = TaskbarQuota.windows(data, false);
        verify(!result[0].known);
        compare(result[1].percent, 83);
        for (var invalidValue of [null, "9", NaN, Infinity, true]) {
            data[0].rows[0].usedPercent = invalidValue;
            verify(!TaskbarQuota.windows(data, false)[1].known);
        }
        data[0].rows[0].usedPercent = 120;
        compare(TaskbarQuota.windows(data, false)[1].percent, 0);
        data[0].rows[0].usedPercent = -5;
        compare(TaskbarQuota.windows(data, false)[1].percent, 100);
    }

    Component { id: multiPanelComponent; Components.TaskbarQuotaCompact { applet: mockApplet } }

    function test_claudeIndependentLanesAndActivation() {
        var claude = {provider: "claude", rows: [
            {lane: "primary", hasPercent: true, usedPercent: 42, resetsAt: "2026-11-19T15:00:00Z"}
        ]};
        mockApplet.providers = fixture().concat([claude]);
        var projected = TaskbarQuota.windows(mockApplet.providers, false, "claude");
        compare(projected[0].percent, 58);
        compare(projected[1].known, false);
        compare(TaskbarQuota.windows(mockApplet.providers, false)[0].percent, 91);
        var panel = createTemporaryObject(multiPanelComponent, testCase, {height: 54, showClaude: true});
        verify(panel);
        wait(30);
        var labels = descendants(panel, "taskbarQuotaPercentage");
        compare(labels.length, 4);
        compare(labels[2].text, "58%");
        compare(labels[3].text, "?");
        var icons = descendants(panel, "taskbarQuotaIcon");
        mouseClick(icons[1]);
        compare(mockApplet.opened, "claude");
        panel.showClaude = false;
        wait(30);
        compare(descendants(panel, "taskbarQuotaPercentage").length, 2);
    }

    function test_dimensionsAreBounded() {
        compare(TaskbarQuota.dimension(NaN, 112, 24, 320), 112);
        compare(TaskbarQuota.dimension("200", 112, 24, 320), 112);
        compare(TaskbarQuota.dimension(999, 112, 24, 320), 320);
        compare(TaskbarQuota.dimension(-1, 112, 24, 320), 24);
        compare(TaskbarQuota.dimension(28, 112, 24, 320), 28);
        compare(TaskbarQuota.dimension(100.8, 112, 24, 320), 101);
    }

    function test_resetMetadataStaysWithEachLane() {
        var providers = fixture();
        var before = JSON.stringify(providers);
        var windows = TaskbarQuota.windows(providers, false);
        compare(windows[0].resetsAt, "2026-11-19T14:37:00.000Z");
        compare(windows[1].resetsAt, "2026-11-24T23:30:00.000Z");
        compare(JSON.stringify(providers), before);
        compare(TaskbarQuota.windows(providers, true)[1].resetsAt, windows[1].resetsAt);
        for (var invalid of [null, true, {}, [], "not-a-date", NaN, Infinity]) {
            providers[0].rows[1].resetsAt = invalid;
            windows = TaskbarQuota.windows(providers, false);
            compare(windows[0].resetsAt, "");
            compare(windows[0].percent, 91);
            compare(windows[1].resetsAt, "2026-11-24T23:30:00.000Z");
        }
        providers[0].rows = providers[0].rows.slice(0, 1);
        compare(TaskbarQuota.windows(providers, false)[0].resetsAt, "");
    }

    function test_settingsValues() {
        var factory = Qt.createComponent("../contents/ui/configTaskbarQuota.qml");
        compare(factory.status, Component.Ready, factory.errorString());
        failOnWarning(/.*/);
        var page = createTemporaryObject(factory, testCase, {
            width: 420, height: 350,
            cfg_taskbarQuotaBarWidth: 180, cfg_taskbarQuotaBarHeight: 14,
            cfg_taskbarQuotaShowPercentages: false, cfg_usageBarsShowUsed: true,
            cfg_taskbarQuotaShowClaude: true
        });
        verify(page);
        compare(page.cfg_taskbarQuotaBarWidth, 180);
        compare(page.cfg_taskbarQuotaBarHeight, 14);
        compare(page.cfg_taskbarQuotaShowPercentages, false);
        compare(page.cfg_usageBarsShowUsed, true);
        compare(page.cfg_taskbarQuotaShowClaude, true);
    }

    function descendants(item, name) {
        var result = [];
        for (var child of item.children) {
            if (child.objectName === name) result.push(child);
            result = result.concat(descendants(child, name));
        }
        return result;
    }

    function test_render_data() {
        return [{tag: "dark", dark: true}, {tag: "light", dark: false}];
    }
    function test_render(data) {
        failOnWarning(/.*/);
        var panel = createTemporaryObject(panelComponent, testCase, {height: 54, width: 240});
        verify(panel);
        panel.Kirigami.Theme.inherit = false;
        panel.Kirigami.Theme.backgroundColor = data.dark ? "#202124" : "#fafafa";
        panel.Kirigami.Theme.textColor = data.dark ? "#fafafa" : "#202124";
        panel.Kirigami.Theme.positiveTextColor = "#28a36a";
        panel.Kirigami.Theme.highlightColor = "#3daee9";
        wait(30);
        var tracks = descendants(panel, "taskbarQuotaTrack");
        var fills = descendants(panel, "taskbarQuotaFill");
        var labels = descendants(panel, "taskbarQuotaPercentage");
        var resets = descendants(panel, "taskbarQuotaReset");
        compare(tracks.length, 2);
        compare(tracks[0].width, 112);
        compare(tracks[0].height, 10);
        fuzzyCompare(fills[0].width / tracks[0].width, 0.91, 0.001);
        fuzzyCompare(fills[1].width / tracks[1].width, 0.83, 0.001);
        compare(labels[0].text, "91%");
        compare(labels[1].text, "83%");
        compare(resets[0].text, "2h 37m");
        compare(resets[1].text, "5d 11h");
        mouseClick(panel, 30, 25);
        compare(mockApplet.opened, "codex");
        mockApplet.opened = "";
        panel.forceActiveFocus();
        keyClick(Qt.Key_Space);
        compare(mockApplet.opened, "codex");
        panel.showPercentages = false;
        verify(!labels[0].visible);
        panel.barWidth = 200;
        tryCompare(tracks[0], "width", 200);
        mockApplet.usageBarsShowUsed = true;
        wait(30);
        labels = descendants(panel, "taskbarQuotaPercentage");
        fills = descendants(panel, "taskbarQuotaFill");
        tracks = descendants(panel, "taskbarQuotaTrack");
        compare(labels[0].text, "9%");
        fuzzyCompare(fills[1].width / tracks[1].width, 0.17, 0.001);
        mockApplet.providers = [];
        wait(30);
        labels = descendants(panel, "taskbarQuotaPercentage");
        fills = descendants(panel, "taskbarQuotaFill");
        compare(labels[0].text, "?");
        compare(fills[0].width, 0);
    }

    function test_resetCountdownUsesLiveClockAtCompactWidth() {
        failOnWarning(/.*/);
        var panel = createTemporaryObject(panelComponent, testCase, {height: 54, barWidth: 28});
        verify(panel);
        panel.width = panel.implicitWidth;
        wait(30);
        var resets = descendants(panel, "taskbarQuotaReset");
        var tracks = descendants(panel, "taskbarQuotaTrack");
        compare(tracks[0].width, 28);
        compare(resets[0].text, "2h 37m");
        compare(resets[1].text, "5d 11h");
        for (var reset of resets) {
            verify(!reset.truncated);
            var position = reset.mapToItem(panel, 0, 0);
            verify(position.x >= 0 && position.x + reset.width <= panel.width);
            verify(position.y >= 0 && position.y + reset.height <= panel.height);
        }
        var width = panel.implicitWidth;
        mockApplet.panelClockMs += 60000;
        tryCompare(resets[0], "text", "2h 36m");
        compare(resets[1].text, "5d 11h");
        compare(panel.implicitWidth, width);
        mockApplet.panelClockMs = Date.UTC(2026, 10, 19, 14, 37);
        tryCompare(resets[0], "text", "now");
        panel.showPercentages = false;
        verify(resets[0].visible);
        verify(resets[1].visible);
        mockApplet.providers = [{provider: "codex", rows: [fixture()[0].rows[1]]}];
        wait(30);
        resets = descendants(panel, "taskbarQuotaReset");
        compare(resets[1].text, "?");
    }
}
