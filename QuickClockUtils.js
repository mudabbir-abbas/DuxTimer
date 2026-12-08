.pragma library

var MAX_INSTANCES = 100;
var MAX_LAPS = 1000;
var MAX_LABEL_LENGTH = 200;
var MAX_DATE_MS = 8640000000000000;
var DEFAULT_SNOOZE_MINUTES = 5;
var MIN_SNOOZE_MINUTES = 1;
var MAX_SNOOZE_MINUTES = 120;

function nowMs() {
    return Date.now();
}

function isFiniteNumber(v) {
    return typeof v === "number" && isFinite(v);
}

function clampInt(v, min, max, fallback) {
    var n = Number(v);
    if (!isFinite(n)) return fallback;
    n = Math.round(n);
    if (n < min) return min;
    if (n > max) return max;
    return n;
}

function cleanLabel(v) {
    return String(v || "").replace(/[\"']/g, "").trim().slice(0, MAX_LABEL_LENGTH);
}

function makeId() {
    return nowMs() + "-" + Math.random().toString(16).slice(2);
}

function normalizeMode(mode) {
    return (mode === "alarm" || mode === "stopwatch" || mode === "timer") ? mode : "timer";
}

function normalizePhase(phase) {
    return (phase === "running" || phase === "paused" || phase === "ringing") ? phase : "idle";
}

function modeName(mode) {
    if (mode === "alarm") return "Alarm";
    if (mode === "stopwatch") return "Stopwatch";
    return "Timer";
}

function actionVerb(action) {
    switch (action) {
    case "pause": return "Pause";
    case "resume": return "Resume";
    case "cancel": return "Cancel";
    case "dismiss": return "Dismiss";
    case "snooze": return "Snooze";
    case "restart": return "Restart";
    case "reset": return "Reset";
    case "lap": return "Lap";
    case "add": return "Add time to";
    case "toggle": return "Toggle";
    default: return "Control";
    }
}

function unitMultiplier(tok) {
    switch ((tok || "").toLowerCase()) {
    case "h": case "hr": case "hrs": case "hour": case "hours":
        return 3600;
    case "m": case "min": case "mins": case "minute": case "minutes":
        return 60;
    case "s": case "sec": case "secs": case "second": case "seconds":
        return 1;
    default:
        return 0;
    }
}

function parseAttachedDuration(tok) {
    var s = String(tok || "").toLowerCase();
    var re = /(\d+(?:\.\d+)?|\.\d+)\s*(hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)/g;
    var total = 0;
    var matchedLen = 0;
    var m;
    while ((m = re.exec(s)) !== null) {
        if (m.index !== matchedLen)
            return 0;
        matchedLen = re.lastIndex;
        var val = parseFloat(m[1]);
        var mult = unitMultiplier(m[2]);
        if (!isFinite(val) || val < 0 || mult === 0)
            return 0;
        total += val * mult;
        if (!isFinite(total))
            return 0;
    }
    return matchedLen === s.length && matchedLen > 0 ? total : 0;
}

function parseTimerParts(parts) {
    var idx = 0;
    var totalSec = 0;
    var hasExplicitUnit = false;
    var numRe = /^(?:\d+(?:\.\d+)?|\.\d+)$/;

    while (idx < parts.length) {
        var tok = parts[idx];
        if (numRe.test(tok)) {
            var val = parseFloat(tok);
            if (!isFinite(val))
                break;
            var nextMult = idx + 1 < parts.length ? unitMultiplier(parts[idx + 1]) : 0;
            if (nextMult > 0) {
                totalSec += val * nextMult;
                hasExplicitUnit = true;
                idx += 2;
                continue;
            }
            if (!hasExplicitUnit && idx === 0) {
                totalSec += val * 60; // bare number = minutes
                idx += 1;
                break;
            }
            break;
        }
        var attached = parseAttachedDuration(tok);
        if (attached > 0) {
            totalSec += attached;
            hasExplicitUnit = true;
            idx += 1;
            continue;
        }
        break;
    }

    var label = cleanLabel(parts.slice(idx).join(" "));
    return {
        seconds: isFinite(totalSec) ? Math.round(totalSec) : 0,
        label: label
    };
}

function formatDurationShort(ms) {
    var total = Math.max(0, Math.ceil(Number(ms) / 1000));
    var h = Math.floor(total / 3600);
    var m = Math.floor((total % 3600) / 60);
    var s = total % 60;
    var parts = [];
    if (h) parts.push(h + "h");
    if (m) parts.push(m + "m");
    if (s || parts.length === 0) parts.push(s + "s");
    return parts.join(" ");
}

function formatCountdown(ms) {
    var total = Math.max(0, Math.ceil(Number(ms) / 1000));
    var h = Math.floor(total / 3600);
    var m = Math.floor((total % 3600) / 60);
    var s = total % 60;
    var p = function(n) { return (n < 10 ? "0" : "") + n; };
    return h > 0 ? h + ":" + p(m) + ":" + p(s) : p(m) + ":" + p(s);
}

function formatElapsed(ms, showTenths) {
    var safeMs = Math.max(0, Number(ms) || 0);
    var totalSec = Math.floor(safeMs / 1000);
    var h = Math.floor(totalSec / 3600);
    var m = Math.floor((totalSec % 3600) / 60);
    var s = totalSec % 60;
    var p = function(n) { return (n < 10 ? "0" : "") + n; };
    var base = h > 0 ? h + ":" + p(m) + ":" + p(s) : p(m) + ":" + p(s);
    if (showTenths) {
        var tenths = Math.floor((safeMs % 1000) / 100);
        return base + "." + tenths;
    }
    return base;
}

function formatClockTime(hour24, minute) {
    var period = hour24 >= 12 ? "PM" : "AM";
    var h12 = hour24 % 12 === 0 ? 12 : hour24 % 12;
    var mm = (minute < 10 ? "0" : "") + minute;
    return h12 + ":" + mm + " " + period;
}

function parseAlarmParts(parts, nowEpochMs) {
    if (!parts || parts.length === 0)
        return null;

    var raw = String(parts[0] || "");
    var consumed = 1;
    if (parts.length > 1 && /^(?:am|pm)$/i.test(String(parts[1]))) {
        raw += parts[1];
        consumed = 2;
    }

    var m = raw.match(/^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/i);
    if (!m)
        return null;

    var hasColon = m[2] !== undefined;
    var ampm = m[3] ? m[3].toLowerCase() : "";
    if (!ampm && !hasColon)
        return null;

    var hour = parseInt(m[1], 10);
    var minute = hasColon ? parseInt(m[2], 10) : 0;
    if (isNaN(hour) || isNaN(minute) || minute < 0 || minute > 59)
        return null;

    var hour24 = hour;
    if (ampm !== "") {
        if (hour < 1 || hour > 12)
            return null;
        if (ampm === "am")
            hour24 = hour === 12 ? 0 : hour;
        else
            hour24 = hour === 12 ? 12 : hour + 12;
    } else if (hour < 0 || hour > 23) {
        return null;
    }

    var now = new Date(isFiniteNumber(nowEpochMs) ? nowEpochMs : nowMs());
    var target = new Date(now.getFullYear(), now.getMonth(), now.getDate(), hour24, minute, 0, 0);
    var isTomorrow = false;
    if (target.getTime() <= now.getTime()) {
        target.setDate(target.getDate() + 1);
        isTomorrow = true;
    }

    var secondsUntil = Math.max(1, Math.ceil((target.getTime() - now.getTime()) / 1000));
    var label = cleanLabel(parts.slice(consumed).join(" "));
    return {
        targetMs: target.getTime(),
        timeStr: formatClockTime(hour24, minute),
        isTomorrow: isTomorrow,
        secondsUntil: secondsUntil,
        label: label
    };
}

function normalizeLaps(laps) {
    if (!Array.isArray(laps)) return [];
    var out = [];
    for (var i = 0; i < laps.length; i++) {
        var l = laps[i];
        if (!l || typeof l !== "object") continue;
        var totalMs = Number(l.totalMs);
        var lapMs = Number(l.lapMs);
        if (!isFinite(totalMs) || totalMs < 0) continue;
        if (!isFinite(lapMs) || lapMs < 0) lapMs = 0;
        out.push({
            index: clampInt(l.index, 1, 1000000000, out.length + 1),
            lapMs: lapMs,
            totalMs: totalMs
        });
    }
    if (out.length > MAX_LAPS)
        out = out.slice(out.length - MAX_LAPS);
    for (var j = 0; j < out.length; j++)
        out[j].index = j + 1;
    return out;
}

function normalizeInstance(raw, nowEpochMs) {
    if (!raw || typeof raw !== "object") return null;
    var mode = normalizeMode(raw.mode);
    var phase = normalizePhase(raw.phase);
    if (phase === "idle") return null;

    var now = isFiniteNumber(nowEpochMs) ? nowEpochMs : nowMs();
    var id = (typeof raw.id === "string" && raw.id.length > 0 && raw.id.length <= 100) ? raw.id : makeId();
    var label = cleanLabel(raw.label);
    var totalMs = Number(raw.totalMs);
    var endAt = Number(raw.endAt);
    var remainingMs = Number(raw.remainingMs);
    var startAt = Number(raw.startAt);
    var accumulatedMs = Number(raw.accumulatedMs);
    var ringAt = Number(raw.ringAt);
    var alarmTime = cleanLabel(raw.alarmTime);

    if (!isFinite(totalMs) || totalMs < 0) totalMs = 0;
    if (!isFinite(remainingMs) || remainingMs < 0) remainingMs = 0;
    if (!isFinite(endAt) || endAt < 0) endAt = 0;
    if (!isFinite(startAt) || startAt < 0) startAt = 0;
    if (!isFinite(accumulatedMs) || accumulatedMs < 0) accumulatedMs = 0;
    if (!isFinite(ringAt) || ringAt < 0) ringAt = 0;

    var item = {
        id: id,
        mode: mode,
        phase: phase,
        endAt: 0,
        remainingMs: 0,
        totalMs: totalMs,
        startAt: 0,
        accumulatedMs: 0,
        laps: [],
        label: label,
        alarmTime: alarmTime,
        ringAt: 0
    };

    if (mode === "stopwatch") {
        item.accumulatedMs = accumulatedMs;
        item.laps = normalizeLaps(raw.laps);
        if (phase === "running") {
            item.startAt = startAt > 0 ? startAt : now;
        } else if (phase === "paused") {
            item.startAt = 0;
        } else {
            // stopwatch doesn't ring; treat as paused
            item.phase = "paused";
            item.startAt = 0;
        }
        return item;
    }

    // timer/alarm
    if (endAt > MAX_DATE_MS) endAt = MAX_DATE_MS;
    item.endAt = endAt;
    item.remainingMs = remainingMs;

    if (phase === "running") {
        if (!(item.endAt > 0)) {
            if (item.remainingMs > 0) item.endAt = now + item.remainingMs;
            else return null;
        }
        if (item.endAt > MAX_DATE_MS) return null;
        if (now >= item.endAt) {
            item.phase = "ringing";
            item.endAt = 0;
            item.remainingMs = 0;
            item.ringAt = ringAt > 0 ? ringAt : now;
        } else {
            item.remainingMs = Math.max(0, item.endAt - now);
        }
    } else if (phase === "paused") {
        if (!(item.remainingMs > 0) && item.endAt > now)
            item.remainingMs = Math.max(0, item.endAt - now);
        if (!(item.remainingMs > 0))
            return null;
        item.endAt = 0;
    } else if (phase === "ringing") {
        item.endAt = 0;
        item.remainingMs = 0;
        item.ringAt = ringAt > 0 ? ringAt : now;
    }

    if (item.totalMs <= 0) {
        if (phase === "running" && item.endAt > now) item.totalMs = Math.max(0, item.endAt - now);
        else if (item.remainingMs > 0) item.totalMs = item.remainingMs;
    }

    return item;
}

function normalizeSnapshot(raw, nowEpochMs) {
    var now = isFiniteNumber(nowEpochMs) ? nowEpochMs : nowMs();
    var src = raw;
    if (typeof src === "string") {
        try { src = JSON.parse(src); } catch (e) { src = null; }
    }
    var instances = [];
    if (src && typeof src === "object") {
        if (Array.isArray(src.instances)) {
            for (var i = 0; i < src.instances.length; i++) {
                var n = normalizeInstance(src.instances[i], now);
                if (n) instances.push(n);
            }
        } else if (src.phase && src.phase !== "idle") {
            var single = normalizeInstance(src, now);
            if (single) instances.push(single);
        }
    }
    if (instances.length > MAX_INSTANCES)
        instances = instances.slice(instances.length - MAX_INSTANCES);

    var selectedId = (src && typeof src.selectedId === "string") ? src.selectedId : "";
    var hasSelected = false;
    for (var j = 0; j < instances.length; j++) {
        if (instances[j].id === selectedId) { hasSelected = true; break; }
    }
    if (!hasSelected)
        selectedId = instances.length ? instances[instances.length - 1].id : "";

    return { instances: instances, selectedId: selectedId };
}

function isActive(item) {
    return !!(item && item.phase && item.phase !== "idle");
}

function instanceLabel(item) {
    var name = modeName(item.mode);
    if (item && item.label)
        return name + " · " + item.label;
    if (item && item.mode === "alarm" && item.alarmTime)
        return name + " · " + item.alarmTime;
    return name;
}

function displayTime(item, nowEpochMs) {
    var now = isFiniteNumber(nowEpochMs) ? nowEpochMs : nowMs();
    if (!item) return "";
    if (item.mode === "stopwatch") {
        var ms = (item.accumulatedMs || 0) + (item.phase === "running" && item.startAt > 0 ? Math.max(0, now - item.startAt) : 0);
        return formatElapsed(ms, false);
    }
    if (item.phase === "ringing") return "ringing";
    if (item.phase === "paused") return formatCountdown(item.remainingMs || 0);
    if (item.phase === "running") return formatCountdown(Math.max(0, (item.endAt || 0) - now));
    return "";
}

function instanceSummary(item, nowEpochMs) {
    if (!item) return "";
    var parts = [instanceLabel(item), item.phase];
    var t = displayTime(item, nowEpochMs);
    if (t) parts.push(t);
    parts.push("id=" + item.id);
    return parts.join(" | ");
}

function allowedActions(item) {
    if (!item) return [];
    if (item.mode === "stopwatch") {
        if (item.phase === "running") return ["pause", "lap", "reset", "toggle"];
        if (item.phase === "paused") return ["resume", "reset", "toggle"];
        return ["reset"];
    }
    if (item.mode === "alarm") {
        if (item.phase === "running") return ["cancel", "dismiss"];
        if (item.phase === "paused") return ["resume", "cancel", "dismiss"]; // paused alarms are rare, but handle safely
        if (item.phase === "ringing") return ["snooze", "dismiss"];
        return [];
    }
    // timer
    if (item.phase === "running") return ["pause", "add", "cancel", "toggle"];
    if (item.phase === "paused") return ["resume", "add", "cancel", "toggle"];
    if (item.phase === "ringing") return ["restart", "dismiss"];
    return [];
}

function canDo(item, action) {
    var acts = allowedActions(item);
    for (var i = 0; i < acts.length; i++)
        if (acts[i] === action) return true;
    // toggle maps
    if (action === "toggle") return canDo(item, "pause") || canDo(item, "resume");
    if (action === "reset" && item && item.mode === "stopwatch") return true;
    if (action === "cancel" && item) return true;
    if (action === "dismiss" && item) return true;
    return false;
}

function resolveTarget(instances, cmd, nowEpochMs) {
    var list = Array.isArray(instances) ? instances.filter(isActive) : [];
    var instanceId = cmd && cmd.instanceId ? String(cmd.instanceId) : "";
    var mode = cmd && cmd.mode ? normalizeMode(cmd.mode) : "";
    var action = cmd && cmd.action ? String(cmd.action) : "";

    if (instanceId) {
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === instanceId) {
                if (action && !canDo(list[i], action))
                    return { ok: false, error: "Action '" + action + "' is not valid for " + instanceSummary(list[i], nowEpochMs) + ".", candidates: [list[i]] };
                return { ok: true, item: list[i], candidates: [list[i]] };
            }
        }
        return { ok: false, error: "No active instance with id '" + instanceId + "'.", candidates: list };
    }

    var pool = list;
    if (mode) {
        pool = [];
        for (var j = 0; j < list.length; j++)
            if (list[j].mode === mode) pool.push(list[j]);
    }

    if (action) {
        var filtered = [];
        for (var k = 0; k < pool.length; k++)
            if (canDo(pool[k], action)) filtered.push(pool[k]);
        pool = filtered;
    }

    if (pool.length === 1)
        return { ok: true, item: pool[0], candidates: pool };

    if (pool.length === 0) {
        if (list.length === 0)
            return { ok: false, error: "No active timers, alarms, or stopwatches.", candidates: [] };
        return { ok: false, error: "No matching active instance for that action.", candidates: list };
    }

    return { ok: false, error: "Multiple instances match. Specify instanceId.", candidates: pool };
}

function disambiguationMessage(result, nowEpochMs) {
    var msg = result && result.error ? result.error : "Target is ambiguous.";
    var candidates = (result && result.candidates) ? result.candidates : [];
    if (candidates.length > 0) {
        msg += " Active: ";
        var parts = [];
        for (var i = 0; i < candidates.length; i++)
            parts.push(instanceSummary(candidates[i], nowEpochMs));
        msg += parts.join(" || ");
    }
    msg += " Use an explicit instanceId.";
    return msg;
}

function makeCommand(action, opts) {
    var o = opts || {};
    var cmd = {
        id: makeId(),
        action: String(action || "")
    };
    if (o.instanceId) cmd.instanceId = String(o.instanceId);
    if (o.mode) cmd.mode = normalizeMode(o.mode);
    if (o.seconds !== undefined) cmd.seconds = Number(o.seconds);
    if (o.minutes !== undefined) cmd.minutes = Number(o.minutes);
    if (o.label !== undefined) cmd.label = cleanLabel(o.label);
    if (o.targetMs !== undefined) cmd.targetMs = Number(o.targetMs);
    if (o.timeStr !== undefined) cmd.timeStr = String(o.timeStr);
    return cmd;
}
