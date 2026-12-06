# Quick Timer for DMS

Quick Timer adds countdown timers, clock alarms, and a stopwatch to Dux Modular Shell (DMS). Active items appear in the bar, and an alert notifies you when a timer or alarm finishes.

This plugin was made with AI assistance. This repository exists primarily to provide DMS with a Git source for plugin updates.

## Requirements

- DMS 1.5.0 or newer

## Install

Clone the repository into your DMS plugins directory:

```bash
git clone https://github.com/mudabbir-abbas/DuxTimer.git ~/.config/dms/plugins/DuxTimer
```

In DMS, open **Settings → Plugins**, scan for plugins, and enable **Quick Timer**. Add its widget to your bar if you want the active item pill to appear there.

To update the plugin later, run:

```bash
dms plugins update duxTimer
```

## Use from the launcher

Open the launcher and type the `quick` trigger followed by an action:

```text
quick timer 10
quick timer 1h 20m tea
quick alarm 7:30AM
quick alarm 07:30 standup
quick stopwatch
```

- A bare timer number means minutes. You can also use units such as `h`, `m`, and `s`.
- Add text after a timer duration or alarm time to label it.
- Alarms ring at the next matching clock time (tomorrow if that time has already passed today).

### Controls and disambiguation

Controls are shown per active instance and act on an explicit target.

- **Timers:** pause/resume, add 1 minute, cancel, restart when finished.
- **Alarms:** cancel while scheduled; **snooze** or dismiss while ringing. Alarms do not support `+1 minute` (use snooze instead).
- **Stopwatch:** pause/resume, lap, reset.

If more than one instance could match a generic control (for example `quick pause` or `quick snooze`), the launcher shows one suggestion per valid target instead of guessing.

## Use from IPC (terminal)

The IPC target is `quicktimer`. Actions that control an existing item take an explicit `instanceId` when there is more than one possible target; otherwise the command fails safely and prints the active IDs.

```bash
dms ipc call quicktimer list
dms ipc call quicktimer status

dms ipc call quicktimer startTimer 600 "tea"
dms ipc call quicktimer startAlarm 7:30AM "wake up"
dms ipc call quicktimer startStopwatch ""

dms ipc call quicktimer pause <instanceId>
dms ipc call quicktimer resume <instanceId>
dms ipc call quicktimer add 60 <instanceId>      # timers only
dms ipc call quicktimer snooze <instanceId> 10    # ringing alarms only (minutes optional)
dms ipc call quicktimer dismiss <instanceId>
dms ipc call quicktimer cancel <instanceId>
dms ipc call quicktimer restart <instanceId>      # finished timers only
dms ipc call quicktimer lap <instanceId>
dms ipc call quicktimer reset <instanceId>        # stopwatch
```

## Settings

In **Settings → Plugins → Quick Timer**, you can:

- Turn the completion sound on or off.
- Set how long a finished timer/alarm stays in the bar before it is dismissed. Set this to `0` to keep it visible until you dismiss it.
- Set the **snooze duration** (default 5 minutes) used when snoozing a ringing alarm.

## License

Quick Timer is licensed under the MIT License. See [LICENSE](LICENSE).
