import QtQuick
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins
import "QuickClockUtils.js" as T

PluginComponent {
    id: root

    layerNamespacePlugin: "quickclock"
    popoutWidth: 340
    popoutHeight: Math.min(640, 280 + Math.ceil(root.instances.length / 2) * 44
                           + (root.mode === "stopwatch" && root.laps && root.laps.length > 0 ? 120 : 0))

    property string mode: "timer"
    property string phase: "idle"
    property double endAt: 0
    property double remainingMs: 0
    property double totalMs: 0
    property string timerLabel: ""
    property string alarmTime: ""
    property double startAt: 0
    property double accumulatedMs: 0
    property var laps: []
    property var instances: []
    property string instanceId: ""
    property double nowMs: Date.now()
    property string lastRaw: ""

    visible: phase !== "idle"

    readonly property double remMs: phase === "running" ? Math.max(0, endAt - nowMs)
                                  : phase === "paused" ? remainingMs : 0
    readonly property double stopwatchMs: mode === "stopwatch"
                                  ? ((phase === "running" ? Math.max(0, nowMs - startAt) : 0) + accumulatedMs)
                                  : 0
    readonly property real progress: totalMs > 0 ? Math.min(1, remMs / totalMs) : 0
    readonly property string pillText: {
        if (phase === "ringing") return mode === "alarm" ? "Alarm" : "Done"
        if (mode === "stopwatch") return T.formatElapsed(stopwatchMs, false)
        if (mode === "alarm") return alarmTime !== "" ? alarmTime : T.formatCountdown(remMs)
        return T.formatCountdown(remMs)
    }
    readonly property int activeCount: instances.filter(x => T.isActive(x)).length
    readonly property color pillColor: phase === "ringing" ? Theme.error
                                     : phase === "paused" ? Theme.surfaceVariantText
                                     : Theme.primary
    readonly property string pillIcon: {
        if (phase === "ringing") return "alarm_on"
        if (phase === "paused") return "pause"
        if (mode === "alarm") return "alarm"
        if (mode === "stopwatch") return "timer"
        return "timer"
    }

    function send(action, opts) {
        const payload = Object.assign({ action: action, instanceId: root.instanceId }, opts || {})
        PluginService.setGlobalVar("quickclock", "cmd", JSON.stringify(T.makeCommand(action, payload)))
    }

    function selectInstance(id) {
        const item = instances.find(x => x.id === id)
        if (!item)
            return
        instanceId = item.id
        mode = item.mode || "timer"
        phase = item.phase || "idle"
        endAt = Number(item.endAt) || 0
        remainingMs = Number(item.remainingMs) || 0
        totalMs = Number(item.totalMs) || 0
        timerLabel = item.label || ""
        alarmTime = item.alarmTime || ""
        startAt = Number(item.startAt) || 0
        accumulatedMs = Number(item.accumulatedMs) || 0
        laps = Array.isArray(item.laps) ? item.laps : []
    }

    function instanceTabText(item) {
        return T.instanceLabel(item)
    }

    function sync() {
        nowMs = Date.now()
        const raw = PluginService.getGlobalVar("quickclock", "timer", "")
        if (raw === lastRaw)
            return
        lastRaw = raw
        const snap = T.normalizeSnapshot(raw, nowMs)
        instances = snap.instances
        const selected = instances.find(x => x.id === (snap.selectedId || instanceId)) || instances[instances.length - 1] || null
        if (selected) {
            selectInstance(selected.id)
        } else {
            instanceId = ""
            mode = "timer"
            phase = "idle"
            endAt = 0
            remainingMs = 0
            totalMs = 0
            timerLabel = ""
            alarmTime = ""
            startAt = 0
            accumulatedMs = 0
            laps = []
        }
    }

    Timer {
        interval: root.phase === "running" ? (root.mode === "stopwatch" ? 100 : 250) : 500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.sync()
    }

    component TimerButton: StyledRect {
        id: btn
        property string icon: ""
        property string text: ""
        signal clicked()

        width: btnRow.implicitWidth + Theme.spacingM * 2
        height: 40
        radius: Theme.cornerRadius
        color: btnMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh

        Row {
            id: btnRow
            anchors.centerIn: parent
            spacing: Theme.spacingXS

            DankIcon {
                visible: btn.icon !== ""
                name: btn.icon
                size: 18
                color: Theme.primary
                anchors.verticalCenter: parent.verticalCenter
            }
            StyledText {
                text: btn.text
                font.pixelSize: Theme.fontSizeMedium
                color: Theme.surfaceText
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS

            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: {
                    // Safe no-guess toggle only for timer/stopwatch when a single instance is selected.
                    if ((root.mode === "timer" || root.mode === "stopwatch") && (root.phase === "running" || root.phase === "paused"))
                        root.send("toggle")
                }
            }

            DankIcon {
                name: root.pillIcon
                size: root.iconSize
                color: root.pillColor
                anchors.verticalCenter: parent.verticalCenter
            }
            StyledText {
                text: root.activeCount > 1 ? root.pillText + " · " + root.activeCount : root.pillText
                font.pixelSize: Theme.fontSizeMedium
                color: root.phase === "ringing" ? Theme.error : Theme.surfaceText
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXS

            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: {
                    if ((root.mode === "timer" || root.mode === "stopwatch") && (root.phase === "running" || root.phase === "paused"))
                        root.send("toggle")
                }
            }

            DankIcon {
                name: root.pillIcon
                size: root.iconSize
                color: root.pillColor
                anchors.horizontalCenter: parent.horizontalCenter
            }
            StyledText {
                text: root.activeCount > 1 ? root.pillText + " · " + root.activeCount : root.pillText
                font.pixelSize: Theme.fontSizeSmall
                color: root.phase === "ringing" ? Theme.error : Theme.surfaceText
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    popoutContent: Component {
        PopoutComponent {
            id: pop

            headerText: T.modeName(root.mode)
            detailsText: root.timerLabel !== "" ? root.timerLabel
                       : root.mode === "alarm" && root.alarmTime !== "" ? "Scheduled for " + root.alarmTime
                       : root.mode === "stopwatch" ? (root.phase === "paused" ? "Paused" : "Running")
                       : root.phase === "idle" ? "Start a timer, alarm, or stopwatch" : ""
            showCloseButton: true

            Column {
                width: parent.width
                spacing: Theme.spacingM

                Flow {
                    visible: root.instances.length > 1
                    width: parent.width
                    spacing: Theme.spacingXS
                    Repeater {
                        model: root.instances
                        delegate: StyledRect {
                            width: Math.floor((parent.width - Theme.spacingXS) / 2)
                            height: 38
                            radius: Theme.cornerRadius
                            color: modelData.id === root.instanceId ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh

                            StyledText {
                                anchors.centerIn: parent
                                width: parent.width - Theme.spacingS
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                color: modelData.id === root.instanceId ? Theme.primary : Theme.surfaceText
                                text: root.instanceTabText(modelData)
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectInstance(modelData.id)
                            }
                        }
                    }
                }

                StyledText {
                    visible: root.phase !== "idle"
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: {
                        if (root.phase === "ringing")
                            return root.mode === "alarm" ? "Alarm!" : "Time's up"
                        if (root.mode === "alarm" && root.alarmTime !== "")
                            return root.alarmTime
                        if (root.mode === "stopwatch")
                            return T.formatElapsed(root.stopwatchMs, true)
                        return T.formatCountdown(root.remMs)
                    }
                    font.pixelSize: Theme.fontSizeXLarge * 2
                    font.weight: Font.Bold
                    color: root.phase === "ringing" ? Theme.error : Theme.surfaceText
                }

                StyledText {
                    visible: root.phase === "running" && root.mode === "alarm"
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "In " + T.formatCountdown(root.remMs)
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                }

                StyledRect {
                    visible: (root.phase === "running" || root.phase === "paused") && root.mode === "timer"
                    width: parent.width
                    height: 6
                    radius: 3
                    color: Theme.surfaceContainerHighest

                    StyledRect {
                        width: parent.width * root.progress
                        height: parent.height
                        radius: 3
                        color: Theme.primary
                    }
                }

                Item {
                    visible: root.phase !== "idle"
                    width: parent.width
                    height: controls.implicitHeight

                    Row {
                        id: controls
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.spacingS

                        // Timer controls
                        TimerButton {
                            visible: root.mode === "timer" && root.phase === "running"
                            icon: "pause"
                            text: "Pause"
                            onClicked: root.send("pause")
                        }
                        TimerButton {
                            visible: root.mode === "timer" && root.phase === "paused"
                            icon: "play_arrow"
                            text: "Resume"
                            onClicked: root.send("resume")
                        }
                        TimerButton {
                            visible: root.mode === "timer" && (root.phase === "running" || root.phase === "paused")
                            icon: "add"
                            text: "1 min"
                            onClicked: root.send("add", { seconds: 60 })
                        }
                        TimerButton {
                            visible: root.mode === "timer" && root.phase === "ringing"
                            icon: "replay"
                            text: "Restart"
                            onClicked: root.send("restart")
                        }
                        TimerButton {
                            visible: root.mode === "timer" && root.phase !== "idle"
                            icon: root.phase === "ringing" ? "check" : "close"
                            text: root.phase === "ringing" ? "Dismiss" : "Cancel"
                            onClicked: {
                                root.send(root.phase === "ringing" ? "dismiss" : "cancel")
                                if (root.phase === "ringing")
                                    pop.closePopout()
                            }
                        }

                        // Alarm controls (no +1 min)
                        TimerButton {
                            visible: root.mode === "alarm" && root.phase === "ringing"
                            icon: "snooze"
                            text: "Snooze"
                            onClicked: root.send("snooze")
                        }
                        TimerButton {
                            visible: root.mode === "alarm"
                            icon: root.phase === "ringing" ? "check" : "close"
                            text: root.phase === "ringing" ? "Dismiss" : "Cancel"
                            onClicked: {
                                root.send(root.phase === "ringing" ? "dismiss" : "cancel")
                                if (root.phase === "ringing")
                                    pop.closePopout()
                            }
                        }

                        // Stopwatch controls
                        TimerButton {
                            visible: root.mode === "stopwatch" && root.phase === "running"
                            icon: "pause"
                            text: "Pause"
                            onClicked: root.send("pause")
                        }
                        TimerButton {
                            visible: root.mode === "stopwatch" && root.phase === "paused"
                            icon: "play_arrow"
                            text: "Resume"
                            onClicked: root.send("resume")
                        }
                        TimerButton {
                            visible: root.mode === "stopwatch" && root.phase === "running"
                            icon: "flag"
                            text: "Lap"
                            onClicked: root.send("lap")
                        }
                        TimerButton {
                            visible: root.mode === "stopwatch"
                            icon: "close"
                            text: "Reset"
                            onClicked: {
                                root.send("reset")
                                pop.closePopout()
                            }
                        }
                    }
                }

                // Laps list for stopwatch
                Column {
                    visible: root.mode === "stopwatch" && root.laps && root.laps.length > 0
                    width: parent.width
                    spacing: Theme.spacingXS

                    StyledText {
                        text: "Laps"
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                    }

                    ListView {
                        width: parent.width
                        height: Math.min(120, (root.laps ? root.laps.length : 0) * 24)
                        clip: true
                        model: (root.laps || []).slice().reverse()
                        delegate: Row {
                            width: ListView.view.width
                            height: 24
                            spacing: Theme.spacingS

                            StyledText {
                                width: 54
                                text: "Lap " + modelData.index
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                            StyledText {
                                width: (parent.width - 54 - Theme.spacingS) / 2
                                text: "+" + T.formatElapsed(modelData.lapMs, true)
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceText
                            }
                            StyledText {
                                width: (parent.width - 54 - Theme.spacingS) / 2
                                horizontalAlignment: Text.AlignRight
                                text: T.formatElapsed(modelData.totalMs, true)
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                        }
                    }
                }

                StyledText {
                    visible: root.phase === "idle"
                    text: "Quick start"
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                }

                Flow {
                    visible: root.phase === "idle"
                    width: parent.width
                    spacing: Theme.spacingS

                    TimerButton {
                        icon: "timer"
                        text: "Stopwatch"
                        onClicked: root.send("startStopwatch")
                    }

                    Repeater {
                        model: [5, 10, 15, 25]
                        TimerButton {
                            text: modelData + " min"
                            onClicked: root.send("startTimer", { seconds: modelData * 60 })
                        }
                    }
                }

                StyledText {
                    visible: root.phase === "idle"
                    width: parent.width
                    text: "Set an alarm from the launcher, e.g. \"qc alarm 7:30AM\"."
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
