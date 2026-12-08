import QtQuick
import qs.Common
import qs.Services
import "QuickClockUtils.js" as T

// Launcher adapter: parses input and emits explicit, unambiguous commands.
QtObject {
    id: root

    property var pluginService: null
    property string pluginId: "quickclock"
    property string trigger: "qc"

    signal itemsChanged

    function snapshot() {
        const raw = PluginService.getGlobalVar("quickclock", "timer", "")
        return T.normalizeSnapshot(raw, Date.now())
    }

    function sendCommand(payload) {
        PluginService.setGlobalVar("quickclock", "cmd", JSON.stringify(T.makeCommand(payload.action, payload)))
    }

    function actionItem(name, icon, comment, payload, category) {
        return {
            name: name,
            icon: icon,
            comment: comment || "",
            action: JSON.stringify(payload),
            categories: [category || "QuickClock"]
        }
    }

    function categoryForMode(mode) {
        if (mode === "alarm") return "Alarm"
        if (mode === "stopwatch") return "Stopwatch"
        return "Timer"
    }

    function controlItemsForInstance(item, now) {
        const items = []
        const mode = item.mode
        const phase = item.phase
        const cat = categoryForMode(mode)
        const label = T.instanceLabel(item)
        const id = item.id

        if (mode === "timer") {
            if (phase === "running") {
                items.push(actionItem("Pause " + label, "material:pause", T.displayTime(item, now), { action: "pause", instanceId: id }, cat))
                items.push(actionItem("Add 1 minute to " + label, "material:add", T.displayTime(item, now), { action: "add", seconds: 60, instanceId: id }, cat))
                items.push(actionItem("Cancel " + label, "material:close", "", { action: "cancel", instanceId: id }, cat))
            } else if (phase === "paused") {
                items.push(actionItem("Resume " + label, "material:play_arrow", T.displayTime(item, now), { action: "resume", instanceId: id }, cat))
                items.push(actionItem("Add 1 minute to " + label, "material:add", T.displayTime(item, now), { action: "add", seconds: 60, instanceId: id }, cat))
                items.push(actionItem("Cancel " + label, "material:close", "", { action: "cancel", instanceId: id }, cat))
            } else if (phase === "ringing") {
                items.push(actionItem("Restart " + label, "material:replay", "", { action: "restart", instanceId: id }, cat))
                items.push(actionItem("Dismiss " + label, "material:check", "", { action: "dismiss", instanceId: id }, cat))
            }
        } else if (mode === "alarm") {
            if (phase === "running") {
                items.push(actionItem("Cancel " + label, "material:close", "Scheduled for " + (item.alarmTime || T.displayTime(item, now)), { action: "cancel", instanceId: id }, cat))
            } else if (phase === "paused") {
                items.push(actionItem("Resume " + label, "material:play_arrow", T.displayTime(item, now), { action: "resume", instanceId: id }, cat))
                items.push(actionItem("Cancel " + label, "material:close", "", { action: "cancel", instanceId: id }, cat))
            } else if (phase === "ringing") {
                items.push(actionItem("Snooze " + label, "material:snooze", "Default snooze", { action: "snooze", instanceId: id }, cat))
                items.push(actionItem("Dismiss " + label, "material:check", "", { action: "dismiss", instanceId: id }, cat))
            }
        } else if (mode === "stopwatch") {
            if (phase === "running") {
                items.push(actionItem("Pause " + label, "material:pause", T.displayTime(item, now), { action: "pause", instanceId: id }, cat))
                items.push(actionItem("Lap " + label, "material:flag", T.displayTime(item, now), { action: "lap", instanceId: id }, cat))
                items.push(actionItem("Reset " + label, "material:close", "", { action: "reset", instanceId: id }, cat))
            } else if (phase === "paused") {
                items.push(actionItem("Resume " + label, "material:play_arrow", T.displayTime(item, now), { action: "resume", instanceId: id }, cat))
                items.push(actionItem("Reset " + label, "material:close", "", { action: "reset", instanceId: id }, cat))
            }
        }
        return items
    }

    function disambiguationItems(action, instances, now, opts) {
        const items = []
        const filtered = []
        for (let i = 0; i < instances.length; i++) {
            if (T.canDo(instances[i], action)) filtered.push(instances[i])
        }
        for (let j = 0; j < filtered.length; j++) {
            const item = filtered[j]
            const cat = categoryForMode(item.mode)
            const label = T.instanceLabel(item)
            let name = T.actionVerb(action) + " " + label
            let icon = "material:touch_app"
            let comment = T.displayTime(item, now)
            if (action === "pause") icon = "material:pause"
            else if (action === "resume") icon = "material:play_arrow"
            else if (action === "cancel" || action === "reset") icon = "material:close"
            else if (action === "dismiss") icon = "material:check"
            else if (action === "snooze") { icon = "material:snooze"; comment = "Snooze this alarm" }
            else if (action === "restart") icon = "material:replay"
            else if (action === "lap") icon = "material:flag"
            else if (action === "add") { icon = "material:add"; name = "Add 1 minute to " + label; comment = T.displayTime(item, now) }

            const payload = { action: action, instanceId: item.id }
            if (action === "add") payload.seconds = (opts && opts.seconds) ? opts.seconds : 60
            if (action === "snooze" && opts && opts.minutes) payload.minutes = opts.minutes
            items.push(actionItem(name, icon, comment, payload, cat))
        }
        return items
    }

    function parseControlQuery(sub, rest) {
        const controlActions = {
            "pause": "pause",
            "resume": "resume",
            "cancel": "cancel",
            "dismiss": "dismiss",
            "snooze": "snooze",
            "restart": "restart",
            "reset": "reset",
            "lap": "lap"
        }
        if (controlActions[sub])
            return { action: controlActions[sub], rest: rest }
        if (sub === "add") {
            // "add 1m" / "add 60" / "add 1 min"
            const parsed = T.parseTimerParts(rest.length > 0 ? rest : ["1", "min"])
            const seconds = parsed.seconds > 0 ? parsed.seconds : 60
            return { action: "add", seconds: seconds, rest: [] }
        }
        return null
    }

    function getItems(query) {
        const q = (query || "").trim()
        const parts = q === "" ? [] : q.split(/\s+/)
        const sub = parts.length > 0 ? parts[0].toLowerCase() : ""
        const rest = parts.slice(1)
        const items = []
        const st = snapshot()
        const now = Date.now()
        const active = st.instances.filter(x => T.isActive(x))

        // Explicit create flows
        if (sub === "timer" && rest.length > 0) {
            const parsed = T.parseTimerParts(rest)
            const secs = parsed.seconds
            if (secs > 0) {
                items.push(actionItem(
                    "Start timer " + rest.join(" "),
                    "material:timer",
                    parsed.label !== "" ? parsed.label : "Notifies you when it finishes",
                    { action: "startTimer", seconds: secs, label: parsed.label },
                    "Timer"
                ))
            }
            return items
        }

        if (sub === "alarm") {
            if (rest.length > 0) {
                const alarm = T.parseAlarmParts(rest, now)
                if (alarm) {
                    items.push(actionItem(
                        "Set alarm " + rest.join(" "),
                        "material:alarm",
                        (alarm.label !== "" ? alarm.label + " · " : "") + "Rings in " + T.formatDurationShort(alarm.secondsUntil * 1000) + (alarm.isTomorrow ? " (tomorrow)" : ""),
                        { action: "startAlarm", targetMs: alarm.targetMs, timeStr: alarm.timeStr, label: alarm.label },
                        "Alarm"
                    ))
                }
            } else {
                items.push({
                    name: "Set an alarm",
                    icon: "material:alarm",
                    comment: "Example: qc alarm 7:30AM wake up",
                    action: "noop",
                    categories: ["Alarm"]
                })
            }
            return items
        }

        if (sub === "stopwatch" || sub === "sw") {
            const sws = active.filter(x => x.mode === "stopwatch")
            const subCmd = rest.length > 0 ? rest[0].toLowerCase() : ""
            const controlMap = { "pause": "pause", "stop": "pause", "resume": "resume", "start": "resume", "lap": "lap", "reset": "reset", "cancel": "reset" }
            if (controlMap[subCmd]) {
                const wanted = controlMap[subCmd]
                const candidates = sws.filter(x => T.canDo(x, wanted))
                if (candidates.length === 1) {
                    return controlItemsForInstance(candidates[0], now).filter(x => JSON.parse(x.action).action === wanted)
                }
                if (candidates.length > 1) {
                    return disambiguationItems(wanted, candidates, now)
                }
                // fall through to start option if no controllable stopwatch
            }
            if (subCmd === "" || !controlMap[subCmd]) {
                const lbl = T.cleanLabel(rest.join(" "))
                items.push(actionItem(
                    lbl !== "" ? "Start stopwatch: " + lbl : "Start stopwatch",
                    "material:timer",
                    lbl !== "" ? lbl : "Track elapsed time",
                    { action: "startStopwatch", label: lbl },
                    "Stopwatch"
                ))
            }
            return items
        }

        // Generic control intents: show safe disambiguation/suggestions
        const control = parseControlQuery(sub, rest)
        if (control) {
            const candidates = active.filter(x => T.canDo(x, control.action))
            if (candidates.length === 0) {
                items.push({
                    name: "No active instance can " + control.action,
                    icon: "material:info",
                    comment: active.length > 0 ? "Pick a specific instance from the list below" : "Start a timer, alarm, or stopwatch first",
                    action: "noop",
                    categories: ["QuickClock"]
                })
                for (let i = 0; i < active.length; i++) {
                    const per = controlItemsForInstance(active[i], now)
                    for (let p = 0; p < per.length; p++) items.push(per[p])
                }
                return items
            }
            return disambiguationItems(control.action, candidates, now, { seconds: control.seconds })
        }

        // Contextual suggestions for active instances (explicit, per-instance)
        if (q === "" || sub === "timer") {
            for (let i = 0; i < active.length; i++) {
                const per = controlItemsForInstance(active[i], now)
                for (let p = 0; p < per.length; p++) items.push(per[p])
            }
        }

        // Quick start suggestions
        if ((q === "" || (sub === "timer" && rest.length === 0)) && active.length === 0) {
            items.push(actionItem(
                "Start stopwatch",
                "material:timer",
                "Track elapsed time",
                { action: "startStopwatch", label: "" },
                "Stopwatch"
            ))
            const presets = [5, 10, 25]
            for (let k = 0; k < presets.length; k++) {
                items.push(actionItem(
                    presets[k] + " minute timer",
                    "material:timer",
                    "",
                    { action: "startTimer", seconds: presets[k] * 60, label: "" },
                    "Timer"
                ))
            }
            items.push({
                name: "Set an alarm",
                icon: "material:alarm",
                comment: "Example: qc alarm 7:30AM",
                action: "noop",
                categories: ["Alarm"]
            })
        } else if (q === "" && active.length > 0) {
            // still offer quick creates below controls
            items.push(actionItem("Start stopwatch", "material:timer", "Track elapsed time", { action: "startStopwatch", label: "" }, "Stopwatch"))
            const presets2 = [5, 10, 25]
            for (let m = 0; m < presets2.length; m++) {
                items.push(actionItem(presets2[m] + " minute timer", "material:timer", "", { action: "startTimer", seconds: presets2[m] * 60, label: "" }, "Timer"))
            }
            items.push({
                name: "Set an alarm",
                icon: "material:alarm",
                comment: "Example: qc alarm 7:30AM",
                action: "noop",
                categories: ["Alarm"]
            })
        }

        return items
    }

    function executeItem(item) {
        if (!item || !item.action)
            return
        if (item.action === "noop")
            return
        try {
            sendCommand(JSON.parse(item.action))
        } catch (e) {
            console.warn("QuickClock: failed to execute launcher item", e)
        }
    }
}
