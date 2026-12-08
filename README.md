# QuickClock for DMS

QuickClock adds timers, alarms, and a stopwatch to DankMaterialShell (DMS). Active items appear in the bar, and an alert notifies you when a timer or alarm finishes.

This plugin was made with AI assistance. This repository exists primarily to provide DMS with a Git source for plugin updates.

## Requirements

- DMS 1.5.0 or newer

## Install

Clone the repository into your DMS plugins directory:

```bash
git clone https://github.com/mudabbir-abbas/QuickClock.git ~/.config/dms/plugins/QuickClock
```

In DMS, open **Settings → Plugins**, scan for plugins, and enable **QuickClock**. Add its widget to your bar if you want the active item pill to appear there.

To update the plugin later, run:

```bash
dms plugins update quickclock
```

## Use from the launcher

Open the launcher and type the `qc` trigger followed by an action:

```text
qc timer 10
qc timer 1h 20m tea
qc alarm 7:30AM
qc alarm 07:30 standup
qc stopwatch
```

- **Timers:** a bare number means minutes. You can also use units such as `h`, `m`, and `s`. Add text after the duration to label it.
- **Alarms:** ring at the next matching clock time (tomorrow if that time has already passed today). Add text after the time to label it.
- **Stopwatch:** tracks elapsed time and supports laps.

### Controls and disambiguation

Controls are shown per active instance and act on an explicit target.

- **Timers:** pause/resume, add 1 minute, cancel, restart when finished.
- **Alarms:** cancel while scheduled; **snooze** or dismiss while ringing. Alarms do not support `+1 minute` (use snooze instead).
- **Stopwatch:** pause/resume, lap, reset.

If more than one instance could match a generic control (for example `qc pause` or `qc snooze`), the launcher shows one suggestion per valid target instead of guessing.

## Use from IPC (terminal)

The IPC target is `quickclock`. Actions that control an existing item take an explicit `instanceId` when there is more than one possible target; otherwise the command fails safely and prints the active IDs.

```bash
dms ipc call quickclock list
dms ipc call quickclock status

dms ipc call quickclock startTimer 600 "tea"
dms ipc call quickclock startAlarm 7:30AM "wake up"
dms ipc call quickclock startStopwatch ""

dms ipc call quickclock pause <instanceId>
dms ipc call quickclock resume <instanceId>
dms ipc call quickclock add 60 <instanceId>      # timers only
dms ipc call quickclock snooze <instanceId> 10    # ringing alarms only (minutes optional)
dms ipc call quickclock dismiss <instanceId>
dms ipc call quickclock cancel <instanceId>
dms ipc call quickclock restart <instanceId>      # finished timers only
dms ipc call quickclock lap <instanceId>
dms ipc call quickclock reset <instanceId>        # stopwatch
```

## Settings

In **Settings → Plugins → QuickClock**, you can:

- Turn the completion sound on or off.
- Set how long a finished timer/alarm stays in the bar before it is dismissed. Set this to `0` to keep it visible until you dismiss it.
- Set the **snooze duration** (default 5 minutes) used when snoozing a ringing alarm.

## License

QuickClock is licensed under the MIT License. See [LICENSE](LICENSE).
