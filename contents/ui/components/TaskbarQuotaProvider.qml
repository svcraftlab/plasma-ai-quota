import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../TaskbarQuota.js" as TaskbarQuota
import "../ThemeContrast.js" as ThemeContrast

FocusScope {
    id: panel

    required property var applet
    property int barWidth: 112
    property int barHeight: 10
    property bool showPercentages: true
    property bool interactive: true
    property string providerID: "codex"
    readonly property var windows: TaskbarQuota.windows(applet.providers, applet.usageBarsShowUsed, providerID)
    readonly property real rowHeight: Math.max(barHeight, percentageMetrics.height)
    readonly property real rowGap: Kirigami.Units.smallSpacing
    readonly property real iconSize: Math.min(32, Math.max(16, height - 8))
    readonly property real percentageWidth: Math.ceil(percentageMetrics.advanceWidth)
    readonly property real resetWidth: Math.ceil(Math.max(resetHoursMetrics.advanceWidth,
        resetDaysMetrics.advanceWidth, resetMinutesMetrics.advanceWidth, resetNowMetrics.advanceWidth))
    readonly property real contentWidth: iconSize + Kirigami.Units.smallSpacing * 3 + barWidth
        + (showPercentages ? percentageWidth + Kirigami.Units.smallSpacing * 2 : 0)
        + resetWidth + Kirigami.Units.smallSpacing * 2
    readonly property color backgroundColor: Kirigami.Theme.backgroundColor

    implicitWidth: Math.ceil(contentWidth)
    implicitHeight: Math.ceil(rowHeight * 2 + rowGap + Kirigami.Units.smallSpacing * 2)
    Layout.minimumWidth: implicitWidth
    Layout.preferredWidth: implicitWidth
    Layout.maximumWidth: implicitWidth
    Layout.minimumHeight: 0
    Layout.preferredHeight: implicitHeight
    activeFocusOnTab: interactive
    Accessible.role: Accessible.Button
    Accessible.name: i18n("Open %1", providerID === "claude" ? "Claude" : "Codex")
    Accessible.description: applet.panelToolTipText()
    Accessible.onPressAction: activate()

    function activate() {
        if (interactive && !applet.openProviderFromPanel(providerID)) {
            applet.expanded = !applet.expanded
        }
    }

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            activate()
            event.accepted = true
        }
    }

    TextMetrics {
        id: percentageMetrics
        text: "100%"
        font: percentageFont.font
    }

    // Reserve stable space for the localized duration units. The live values
    // must not shift the panel every minute as their digit counts change.
    TextMetrics {
        id: resetHoursMetrics
        text: i18n("%1h %2m", 23, 59)
        font: Kirigami.Theme.smallFont
    }

    TextMetrics {
        id: resetDaysMetrics
        text: i18n("%1d %2h", 7, 23)
        font: Kirigami.Theme.smallFont
    }

    TextMetrics {
        id: resetMinutesMetrics
        text: i18np("%1 min", "%1 min", 59)
        font: Kirigami.Theme.smallFont
    }

    TextMetrics {
        id: resetNowMetrics
        text: i18n("now")
        font: Kirigami.Theme.smallFont
    }

    PlainPlasmaLabel {
        id: percentageFont
        visible: false
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
        font.bold: true
    }

    Rectangle {
        anchors.fill: parent
        radius: Kirigami.Units.smallSpacing
        color: "transparent"
        border.width: panel.activeFocus ? 2 : 0
        border.color: Kirigami.Theme.highlightColor
    }

    RowLayout {
        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing * 2

        Kirigami.Icon {
            objectName: "taskbarQuotaIcon"
            source: panel.applet.providerIconSource(panel.providerID)
            isMask: true
            color: ThemeContrast.readableAccentColor(panel.applet.providerColor(panel.providerID),
                panel.backgroundColor, Kirigami.Theme.textColor)
            Layout.preferredWidth: panel.iconSize
            Layout.preferredHeight: panel.iconSize
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            spacing: panel.rowGap

            Repeater {
                model: panel.windows

                delegate: RowLayout {
                    id: quotaRow
                    required property var modelData
                    required property int index
                    readonly property color accent: ThemeContrast.readableAccentColor(
                        index === 0 ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.highlightColor,
                        panel.backgroundColor, Kirigami.Theme.textColor)
                    spacing: Kirigami.Units.smallSpacing * 2
                    Layout.preferredHeight: panel.rowHeight

                    Rectangle {
                        id: track
                        objectName: "taskbarQuotaTrack"
                        Layout.preferredWidth: panel.barWidth
                        Layout.preferredHeight: Math.min(panel.barHeight, panel.height / 3)
                        Layout.alignment: Qt.AlignVCenter
                        radius: height / 2
                        color: panel.applet.withAlpha(Kirigami.Theme.textColor, 0.12)
                        border.width: 1
                        border.color: panel.applet.withAlpha(Kirigami.Theme.textColor, 0.35)

                        Rectangle {
                            objectName: "taskbarQuotaFill"
                            // Exact proportions, including zero and tiny nonzero readings.
                            width: track.width * quotaRow.modelData.percent / 100
                            height: track.height
                            radius: Math.min(width / 2, height / 2)
                            color: quotaRow.accent
                            opacity: quotaRow.modelData.known ? 1 : 0
                        }
                    }

                    PlainPlasmaLabel {
                        objectName: "taskbarQuotaPercentage"
                        visible: panel.showPercentages
                        Layout.preferredWidth: panel.percentageWidth
                        horizontalAlignment: Text.AlignRight
                        font: percentageFont.font
                        text: quotaRow.modelData.known ? i18n("%1%", Math.round(quotaRow.modelData.percent)) : "?"
                    }

                    PlainPlasmaLabel {
                        objectName: "taskbarQuotaReset"
                        Layout.preferredWidth: panel.resetWidth
                        Layout.maximumWidth: panel.resetWidth
                        Layout.minimumWidth: 0
                        font: Kirigami.Theme.smallFont
                        // Explicit relative mode keeps the taskbar countdown
                        // independent of the popup's absolute-time preference.
                        text: panel.applet.resetText(quotaRow.modelData, false) || "?"
                        elide: Text.ElideRight
                        Accessible.name: i18n("Resets %1", text)
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: panel.interactive
        cursorShape: Qt.PointingHandCursor
        onClicked: panel.activate()
    }
}
