import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

RowLayout {
    id: panel
    required property var applet
    property int barWidth: 112
    property int barHeight: 10
    property bool showPercentages: true
    property bool showClaude: false
    property bool interactive: true
    spacing: Kirigami.Units.largeSpacing
    Layout.minimumWidth: implicitWidth
    Layout.preferredWidth: implicitWidth
    Layout.maximumWidth: implicitWidth
    Layout.minimumHeight: 0

    Repeater {
        model: panel.showClaude ? ["codex", "claude"] : ["codex"]
        delegate: TaskbarQuotaProvider {
            required property var modelData
            applet: panel.applet
            providerID: modelData
            barWidth: panel.barWidth
            barHeight: panel.barHeight
            showPercentages: panel.showPercentages
            interactive: panel.interactive
            Layout.fillHeight: true
        }
    }
}
