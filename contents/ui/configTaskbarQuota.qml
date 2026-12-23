import QtQuick
import QtQuick.Controls as Controls
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    property alias cfg_taskbarQuotaBarWidth: barWidth.value
    property int cfg_taskbarQuotaBarWidthDefault: 112
    property alias cfg_taskbarQuotaBarHeight: barHeight.value
    property int cfg_taskbarQuotaBarHeightDefault: 10
    property alias cfg_taskbarQuotaShowPercentages: percentages.checked
    property bool cfg_taskbarQuotaShowPercentagesDefault: true
    property alias cfg_usageBarsShowUsed: used.checked
    property bool cfg_usageBarsShowUsedDefault: false

    property alias cfg_taskbarQuotaShowClaude: claude.checked
    property bool cfg_taskbarQuotaShowClaudeDefault: false

    Kirigami.FormLayout {
        Controls.CheckBox {
            id: claude
            Kirigami.FormData.label: i18n("Panel providers")
            text: i18n("Claude")
        }
        Controls.SpinBox {
            id: barWidth
            Kirigami.FormData.label: i18n("Bar width:")
            from: 24
            to: 320
            value: 112
            editable: true
        }
        Controls.SpinBox {
            id: barHeight
            Kirigami.FormData.label: i18n("Bar height:")
            from: 4
            to: 20
            value: 10
            editable: true
        }
        Controls.CheckBox {
            id: percentages
            text: i18n("Show percentages")
            checked: true
        }
        Controls.CheckBox {
            id: used
            text: i18n("Show used quota instead of remaining")
        }
    }
}
