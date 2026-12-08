import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Modules.Plugins
import "QuickClockUtils.js" as T

// Owns all timer/alarm/stopwatch state. Single source of truth.
PluginComponent {
    id: root
    readonly property string pid: "quickclock"
    property var instances: []
    property string selectedId: ""
    property string lastCmdId: ""
    readonly property bool playSound: pluginData.playSound ?? true
    readonly property int autoDismissSec: pluginData.autoDismiss ?? 30
    readonly property int snoozeMinutes: T.clampInt(pluginData.snoozeMinutes ?? T.DEFAULT_SNOOZE_MINUTES, T.MIN_SNOOZE_MINUTES, T.MAX_SNOOZE_MINUTES, T.DEFAULT_SNOOZE_MINUTES)

    function snapshot() {
        const normalized = T.normalizeSnapshot({ instances: instances, selectedId: selectedId }, Date.now())
        instances = normalized.instances
        selectedId = normalized.selectedId
        return JSON.stringify({ version: 2, instances: instances, selectedId: selectedId })
    }

    function publish() {
        const s = snapshot()
        PluginService.setGlobalVar(pid, "timer", s)
        if (pluginService) pluginService.savePluginState(pid, "timer", s)
        return s
    }

    function findInstance(id) {
        for (let i = 0; i < instances.length; i++)
            if (instances[i].id === id) return instances[i]
        return null
    }

    function replaceInstance(updated) {
        const next = instances.slice()
        const index = next.findIndex(x => x.id === updated.id)
        if (index >= 0) next[index] = updated
        else next.push(updated)
        instances = next
        selectedId = updated.id
    }

    function removeInstance(id) {
        instances = instances.filter(v => v.id !== id)
        if (selectedId === id)
            selectedId = instances.length ? instances[instances.length - 1].id : ""
    }

    function activeInstances() {
        return instances.filter(x => T.isActive(x))
    }

    function result(ok, message, extra) {
        return Object.assign({ ok: !!ok, message: String(message || "") }, extra || {})
    }

    function startTimer(seconds, label) {
        const durationMs = Number(seconds) * 1000
        if (!Number.isFinite(durationMs) || durationMs <= 0)
            return result(false, "Timer duration must be greater than 0.")
        if (durationMs > T.MAX_DATE_MS - Date.now())
            return result(false, "Timer duration is too large.")
        if (instances.length >= T.MAX_INSTANCES)
            return result(false, "Too many active instances (max " + T.MAX_INSTANCES + ").")
        const item = {
            id: T.makeId(),
            mode: "timer",
            phase: "running",
            endAt: Date.now() + durationMs,
            remainingMs: 0,
            totalMs: durationMs,
            startAt: 0,
            accumulatedMs: 0,
            laps: [],
            label: T.cleanLabel(label),
            alarmTime: "",
            ringAt: 0
        }
        instances = instances.concat([item])
        selectedId = item.id
        publish()
        return result(true, "Started timer " + item.id + " for " + T.formatDurationShort(durationMs) + ".", { id: item.id })
    }

    function startAlarm(targetMs, label, timeStr) {
        targetMs = Number(targetMs)
        if (!Number.isFinite(targetMs))
            return result(false, "Alarm time is invalid.")
        if (targetMs <= Date.now())
            return result(false, "Alarm time must be in the future.")
        if (targetMs > T.MAX_DATE_MS)
            return result(false, "Alarm time is too far in the future.")
        if (instances.length >= T.MAX_INSTANCES)
            return result(false, "Too many active instances (max " + T.MAX_INSTANCES + ").")
        const item = {
            id: T.makeId(),
            mode: "alarm",
            phase: "running",
            endAt: targetMs,
            remainingMs: 0,
            totalMs: Math.max(0, targetMs - Date.now()),
            startAt: 0,
            accumulatedMs: 0,
            laps: [],
            label: T.cleanLabel(label),
            alarmTime: T.cleanLabel(timeStr),
            ringAt: 0
        }
        instances = instances.concat([item])
        selectedId = item.id
        publish()
        return result(true, "Started alarm " + item.id + (item.alarmTime ? " for " + item.alarmTime : "") + ".", { id: item.id })
    }

    function startStopwatch(label) {
        if (instances.length >= T.MAX_INSTANCES)
            return result(false, "Too many active instances (max " + T.MAX_INSTANCES + ").")
        const item = {
            id: T.makeId(),
            mode: "stopwatch",
            phase: "running",
            endAt: 0,
            remainingMs: 0,
            totalMs: 0,
            startAt: Date.now(),
            accumulatedMs: 0,
            laps: [],
            label: T.cleanLabel(label),
            alarmTime: "",
            ringAt: 0
        }
        instances = instances.concat([item])
        selectedId = item.id
        publish()
        return result(true, "Started stopwatch " + item.id + ".", { id: item.id })
    }

    function notifyFinished(item) {
        const isAlarm = item.mode === "alarm"
        const title = isAlarm ? "Alarm" : "Timer finished"
        const msg = isAlarm
            ? (item.label ? item.label + (item.alarmTime ? " (" + item.alarmTime + ")" : "") : (item.alarmTime ? "Alarm for " + item.alarmTime : "Your alarm is ringing"))
            : (item.label || "Your timer is up")
        Quickshell.execDetached(["notify-send", "-a", "QuickClock", "-u", "critical", "-i", "alarm-clock", title, msg])
        ToastService.showInfo(title, msg)
        if (playSound)
            Quickshell.execDetached(["sh", "-c", "paplay /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga 2>/dev/null || canberra-gtk-play -i alarm-clock-elapsed 2>/dev/null"])
    }

    function finish(item) {
        if (!item) return
        const x = Object.assign({}, item, { phase: "ringing", endAt: 0, remainingMs: 0, ringAt: Date.now() })
        replaceInstance(x)
        notifyFinished(x)
    }

    function dispatch(cmd) {
        if (!cmd || typeof cmd !== "object")
            return result(false, "Invalid command.")

        const action = String(cmd.action || "")
        if (!action)
            return result(false, "Missing action.")

        if (action === "start" || action === "startTimer")
            return startTimer(cmd.seconds, cmd.label)
        if (action === "startAlarm")
            return startAlarm(cmd.targetMs, cmd.label, cmd.timeStr)
        if (action === "startStopwatch")
            return startStopwatch(cmd.label)
        if (action === "status")
            return result(true, publish())
        if (action === "list") {
            const active = activeInstances()
            if (active.length === 0) return result(true, "No active instances.")
            const lines = active.map(x => T.instanceSummary(x, Date.now()))
            return result(true, lines.join("\n"), { instances: active })
        }

        const resolved = T.resolveTarget(activeInstances(), cmd, Date.now())
        if (!resolved.ok) {
            const msg = T.disambiguationMessage(resolved, Date.now())
            return result(false, msg, { candidates: resolved.candidates || [] })
        }

        const item = Object.assign({}, resolved.item)
        const now = Date.now()

        if (action === "cancel" || action === "dismiss") {
            removeInstance(item.id)
            publish()
            return result(true, (action === "dismiss" ? "Dismissed " : "Cancelled ") + T.instanceLabel(item) + " (" + item.id + ").")
        }

        if (action === "reset") {
            if (item.mode !== "stopwatch")
                return result(false, "Reset is only valid for stopwatches. Use cancel/dismiss for timers or alarms.")
            removeInstance(item.id)
            publish()
            return result(true, "Reset " + T.instanceLabel(item) + " (" + item.id + ").")
        }

        if (action === "pause" || (action === "toggle" && item.phase === "running")) {
            if (item.phase !== "running")
                return result(false, "Nothing to pause for " + T.instanceLabel(item) + ".")
            if (item.mode === "stopwatch") {
                item.accumulatedMs += Math.max(0, now - (item.startAt || now))
                item.startAt = 0
            } else {
                item.remainingMs = Math.max(0, (item.endAt || now) - now)
                item.endAt = 0
            }
            item.phase = "paused"
            replaceInstance(item)
            publish()
            return result(true, "Paused " + T.instanceLabel(item) + ".")
        }

        if (action === "resume" || (action === "toggle" && item.phase === "paused")) {
            if (item.phase !== "paused")
                return result(false, "Nothing to resume for " + T.instanceLabel(item) + ".")
            if (item.mode === "stopwatch") {
                item.startAt = now
            } else {
                const remaining = Math.max(0, Number(item.remainingMs) || 0)
                if (remaining <= 0)
                    return result(false, "Cannot resume: no remaining time.")
                if (remaining > T.MAX_DATE_MS - now)
                    return result(false, "Cannot resume: remaining time is too large.")
                item.endAt = now + remaining
                item.remainingMs = remaining
            }
            item.phase = "running"
            replaceInstance(item)
            publish()
            return result(true, "Resumed " + T.instanceLabel(item) + ".")
        }

        if (action === "lap") {
            if (item.mode !== "stopwatch")
                return result(false, "Lap is only valid for stopwatches.")
            if (item.phase !== "running" && item.phase !== "paused")
                return result(false, "Stopwatch is not active.")
            const elapsed = (item.accumulatedMs || 0) + (item.phase === "running" ? Math.max(0, now - (item.startAt || now)) : 0)
            const laps = Array.isArray(item.laps) ? item.laps.slice() : []
            const prior = laps.length ? (Number(laps[laps.length - 1].totalMs) || 0) : 0
            laps.push({ index: laps.length + 1, lapMs: Math.max(0, elapsed - prior), totalMs: elapsed })
            item.laps = laps.slice(-T.MAX_LAPS)
            for (let i = 0; i < item.laps.length; i++) item.laps[i].index = i + 1
            replaceInstance(item)
            publish()
            return result(true, "Recorded lap " + item.laps.length + " for " + T.instanceLabel(item) + ".")
        }

        if (action === "add") {
            if (item.mode === "alarm")
                return result(false, "Cannot add time to an alarm. Use snooze when it is ringing, or cancel and set a new alarm.")
            if (item.mode === "stopwatch")
                return result(false, "Cannot add time to a stopwatch.")
            if (item.phase !== "running" && item.phase !== "paused")
                return result(false, "Can only add time to a running or paused timer.")
            const requested = Number(cmd.seconds)
            const ms = (Number.isFinite(requested) && requested > 0 ? requested : 60) * 1000
            const baseAt = item.phase === "running" ? (item.endAt || now) : (now + (item.remainingMs || 0))
            if (!Number.isFinite(ms) || ms <= 0)
                return result(false, "Add amount must be greater than 0.")
            if (ms > T.MAX_DATE_MS - baseAt)
                return result(false, "Cannot add that much time.")
            if (item.phase === "running") item.endAt = baseAt + ms
            else item.remainingMs = (item.remainingMs || 0) + ms
            item.totalMs = (item.totalMs || 0) + ms
            replaceInstance(item)
            publish()
            return result(true, "Added " + T.formatDurationShort(ms) + " to " + T.instanceLabel(item) + ".")
        }

        if (action === "snooze") {
            if (item.mode !== "alarm")
                return result(false, "Snooze is only valid for alarms.")
            if (item.phase !== "ringing")
                return result(false, "Alarm can only be snoozed while ringing.")
            const mins = T.clampInt(cmd.minutes !== undefined ? cmd.minutes : snoozeMinutes, T.MIN_SNOOZE_MINUTES, T.MAX_SNOOZE_MINUTES, snoozeMinutes)
            const ms = mins * 60 * 1000
            const target = now + ms
            if (target > T.MAX_DATE_MS)
                return result(false, "Snooze time is too far in the future.")
            item.phase = "running"
            item.endAt = target
            item.remainingMs = ms
            item.totalMs = ms
            item.ringAt = 0
            const d = new Date(target)
            item.alarmTime = T.formatClockTime(d.getHours(), d.getMinutes())
            replaceInstance(item)
            publish()
            return result(true, "Snoozed " + T.instanceLabel(item) + " for " + mins + " minute" + (mins === 1 ? "" : "s") + ".")
        }

        if (action === "restart") {
            if (item.mode !== "timer")
                return result(false, "Restart is only valid for timers. Alarms can be snoozed while ringing.")
            const duration = Number(item.totalMs) || 0
            if (duration <= 0)
                return result(false, "Timer has no duration to restart.")
            if (duration > T.MAX_DATE_MS - now)
                return result(false, "Timer duration is too large to restart.")
            item.phase = "running"
            item.endAt = now + duration
            item.remainingMs = 0
            item.ringAt = 0
            replaceInstance(item)
            publish()
            return result(true, "Restarted " + T.instanceLabel(item) + ".")
        }

        return result(false, "Unknown action '" + action + "'.")
    }

    function pollCommand() {
        const raw = PluginService.getGlobalVar(pid, "cmd", "")
        if (!raw) return
        let c
        try { c = JSON.parse(raw) } catch (e) { return }
        if (!c || !c.id || c.id === lastCmdId) return
        lastCmdId = c.id
        dispatch(c)
    }

    function reconcileRunning(now) {
        let changed = false
        const next = []
        for (let i = 0; i < instances.length; i++) {
            const x = Object.assign({}, instances[i])
            if (x.phase === "running" && x.mode !== "stopwatch" && now >= (x.endAt || 0)) {
                x.phase = "ringing"
                x.remainingMs = 0
                x.endAt = 0
                x.ringAt = now
                next.push(x)
                changed = true
                notifyFinished(x)
            } else if (x.phase === "ringing" && autoDismissSec > 0 && now - (x.ringAt || now) >= autoDismissSec * 1000) {
                changed = true
                // drop
            } else {
                next.push(x)
            }
        }
        if (changed) {
            instances = next
            if (!findInstance(selectedId))
                selectedId = instances.length ? instances[instances.length - 1].id : ""
            publish()
        }
    }

    Timer {
        interval: 250; running: true; repeat: true
        onTriggered: {
            root.pollCommand()
            root.reconcileRunning(Date.now())
        }
    }

    function usageText() {
        return [
            "Usage:",
            "  quickclock status",
            "  quickclock list",
            "  quickclock start-timer <seconds> [label]",
            "  quickclock start-alarm <HH:MM|H:MMAM|7AM> [label]",
            "  quickclock start-stopwatch [label]",
            "  quickclock pause|resume|toggle|cancel|dismiss|restart|reset|lap|snooze <instanceId>",
            "  quickclock add <seconds> <instanceId>",
            "No instanceId: action succeeds only when unambiguous; otherwise this returns active IDs."
        ].join("\n")
    }

    function formatResult(res) {
        if (!res) return "error: no result"
        if (res.ok) return res.message || "ok"
        let msg = "error: " + (res.message || "failed")
        if (res.candidates && res.candidates.length > 0) {
            msg += "\nActive instances:\n" + res.candidates.map(x => "  - " + T.instanceSummary(x, Date.now())).join("\n")
        }
        msg += "\n" + usageText()
        return msg
    }

    IpcHandler {
        target: "quickclock"

        function status(): string { return root.snapshot() }

        function list(): string {
            const active = root.activeInstances()
            if (active.length === 0) return "No active instances."
            return active.map(x => T.instanceSummary(x, Date.now())).join("\n")
        }

        function start(seconds: int): string { return root.formatResult(root.dispatch({ action: "startTimer", seconds: seconds, label: "" })) }
        function startNamed(seconds: int, label: string): string { return root.formatResult(root.dispatch({ action: "startTimer", seconds: seconds, label: label || "" })) }
        function startTimer(seconds: int, label: string): string { return root.formatResult(root.dispatch({ action: "startTimer", seconds: seconds, label: label || "" })) }

        function startAlarm(time: string, label: string): string {
            const parsed = T.parseAlarmParts(String(time || "").trim().split(/\s+/).filter(Boolean), Date.now())
            if (!parsed) return "error: invalid alarm time. Use HH:MM, 7:30AM, or 7AM.\n" + root.usageText()
            return root.formatResult(root.dispatch({ action: "startAlarm", targetMs: parsed.targetMs, timeStr: parsed.timeStr, label: (label && String(label).trim()) ? label : parsed.label }))
        }

        function stopwatch(): string { return root.formatResult(root.dispatch({ action: "startStopwatch", label: "" })) }
        function stopwatchNamed(label: string): string { return root.formatResult(root.dispatch({ action: "startStopwatch", label: label || "" })) }
        function startStopwatch(label: string): string { return root.formatResult(root.dispatch({ action: "startStopwatch", label: label || "" })) }

        function pause(instanceId: string): string { return root.formatResult(root.dispatch({ action: "pause", instanceId: instanceId || "" })) }
        function resume(instanceId: string): string { return root.formatResult(root.dispatch({ action: "resume", instanceId: instanceId || "" })) }
        function toggle(instanceId: string): string { return root.formatResult(root.dispatch({ action: "toggle", instanceId: instanceId || "" })) }
        function add(seconds: int, instanceId: string): string { return root.formatResult(root.dispatch({ action: "add", seconds: seconds, instanceId: instanceId || "" })) }
        function cancel(instanceId: string): string { return root.formatResult(root.dispatch({ action: "cancel", instanceId: instanceId || "" })) }
        function dismiss(instanceId: string): string { return root.formatResult(root.dispatch({ action: "dismiss", instanceId: instanceId || "" })) }
        function reset(instanceId: string): string { return root.formatResult(root.dispatch({ action: "reset", instanceId: instanceId || "" })) }
        function lap(instanceId: string): string { return root.formatResult(root.dispatch({ action: "lap", instanceId: instanceId || "" })) }
        function snooze(instanceId: string, minutes: int): string {
            const cmd = { action: "snooze", instanceId: instanceId || "" }
            if (minutes !== undefined && minutes !== null && Number(minutes) > 0) cmd.minutes = Number(minutes)
            return root.formatResult(root.dispatch(cmd))
        }
        function restart(instanceId: string): string { return root.formatResult(root.dispatch({ action: "restart", instanceId: instanceId || "" })) }
    }

    Component.onCompleted: {
        const oldRaw = PluginService.getGlobalVar(pid, "cmd", "")
        if (oldRaw) { try { lastCmdId = JSON.parse(oldRaw).id || "" } catch (e) {} }

        const saved = pluginService ? pluginService.loadPluginState(pid, "timer", "") : ""
        const normalized = T.normalizeSnapshot(saved, Date.now())
        instances = normalized.instances
        selectedId = normalized.selectedId

        // Reconcile any expired/ringing items at load (no notification spam on restore for already-ringing; only ring newly expired).
        const now = Date.now()
        let changed = false
        const next = []
        for (let i = 0; i < instances.length; i++) {
            const x = Object.assign({}, instances[i])
            if (x.phase === "ringing" && autoDismissSec > 0 && now - (x.ringAt || now) >= autoDismissSec * 1000) {
                changed = true
                continue
            }
            next.push(x)
        }
        instances = next
        if (!findInstance(selectedId))
            selectedId = instances.length ? instances[instances.length - 1].id : ""
        publish()
    }
}
