import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "duxTimer"

    StyledText {
        width: parent.width
        text: "Quick Timer"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "Start timers, alarms, or a stopwatch from the launcher (e.g. \"quick timer 10 tea\", \"quick alarm 7:30AM\", \"quick stopwatch\"). Control active items with explicit targets from the launcher suggestions or via IPC (dms ipc call quicktimer list). Alarms support snooze (not +1 minute)."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    ToggleSetting {
        settingKey: "playSound"
        label: "Play sound"
        description: "Play an alert sound when a timer or alarm finishes"
        defaultValue: true
    }

    SliderSetting {
        settingKey: "autoDismiss"
        label: "Auto-dismiss"
        description: "Remove a finished timer/alarm from the bar after this long (0 = keep until dismissed)"
        defaultValue: 30
        minimum: 0
        maximum: 300
        unit: "sec"
    }

    SliderSetting {
        settingKey: "snoozeMinutes"
        label: "Snooze duration"
        description: "How long a ringing alarm is postponed when you snooze it"
        defaultValue: 5
        minimum: 1
        maximum: 60
        unit: "min"
    }
}
