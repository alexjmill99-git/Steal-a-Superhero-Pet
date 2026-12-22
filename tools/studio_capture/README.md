# Studio MCP capture

How to keep `screen_capture` and `video_capture` working when many Studio windows share this desktop. Root-caused on 2026-11-28 (Studio version-8d7a1009c17e4ff8). Logs and test recordings are in `D:\Roblox\SuperheroPets\capture-debug\`.

## Why captures fail

| Symptom | Cause |
| --- | --- |
| `Request timed out` after exactly 60 s, or `Connection closed` after about 58 s, in **every** Studio window at once, in Edit or Play | **The monitor has gone to sleep.** On AC power, Windows turns the display off after 10 idle minutes. At that moment every Studio process logs `Pushing skip render state` and stops rendering, so no frame ever reaches the capture. It logs `Popping skip render state` when the display wakes. Kernel-Power event 566 matches each transition within 2 s. A Studio window opened while the display is off starts out in skip. Agent activity doesn't count as user input, so overnight and unattended runs hit this. |
| First `video_capture` start in a Studio window that was **launched minimized** hangs until timeout, while `screen_capture` works | The capture engine waits for a window that has never been shown at full size. Un-minimizing the window (no focus needed) lets the pending start finish within a second. A minimized window that has been shown before records normally. A `-WindowStyle Hidden` launch was not affected in testing. |
| `MCP video recording already started` after a timed-out start, followed by `Error, unable to get the file path of the recorded video` on stop | This follows from either hang above. The start is still pending inside Studio. Calling stop while it is still pending cancels it (the log shows `[DFLog::VideoScreenCaptureService] Start failed`). |
| A recording is choppy (about 10 fps, with roughly half of the frames dropped) | Studio's `RenderThrottler` drops a window to **15 fps** after it has been unfocused for `DFIntStudioRenderThrottleFocusLossDelaySeconds` (default 120 s). This applies whether the window is behind others, minimized or hidden. The log line is `Focus lost, throttling in N seconds`. Fixed with the machine changes below. |

## Machine changes applied (2026-11-28, owner-approved)

1. **Display never turns off on AC power.** `powercfg /change monitor-timeout-ac 0` (it was 600 s). System sleep on AC was already Never. To revert: `powercfg /change monitor-timeout-ac 10`.
2. **The unfocused-render throttle is held off for an hour.** `%LOCALAPPDATA%\Roblox\ClientSettings\ClientAppSettings.json`:

   ```json
   {
     "FFlagStudioDelayRenderThrottleOnFocusLoss": "True",
     "DFIntStudioRenderThrottleFocusLossDelaySeconds": "86400"
   }
   ```

   Studio clamps the delay to **3600 s**. An unfocused, covered or minimized window keeps rendering at 60 fps for an hour after it loses focus, and focusing it again restarts the hour. Unfocused recordings now come out at 30 fps with 0 drops. Studio reads this file only at launch, so windows opened before 14:25Z keep the old behavior until restarted. The prefix must be `DFInt`: `FInt` and `SFInt` are ignored, and listing two prefixes for the same name drops the override. This location survives Studio updates, unlike the legacy `Versions\<version>\ClientSettings\` folder. To revert, delete the file.

The following were ruled out. A covered window, an unfocused window and a hidden window all capture correctly. C: has enough free space (about 195 GB; `NoSpaceOnDevice` only appeared at 3.8 GB). The capture folder is writable. The shared MCP hub on `127.0.0.1:13469`, run by the oldest `StudioMCP.exe`, relays all sessions correctly. Restarting the proxy would not help, and it would disconnect every agent.

## Bridge copies stay hidden

`open_private_test` hides its Studio window from launch (2026-12-22). Tested hidden: 60 FPS in Play and 30 FPS recordings with 0 drops. Do not un-minimize or show a bridge copy to record it. [Details and the `show` command](../agent_bridge/docs/technical-reference.md#background-studio-windows)

## Procedure

1. The display setting above already keeps the display awake. If that setting is ever reverted, or on another machine, use the helper below. It holds a display-required power request. It changes no settings and is released when it exits (default 60 minutes). It does not prevent a manual lock or a closed lid.

   ```powershell
   Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','tools/studio_capture/keep_display_on.ps1','-Minutes','60'
   powershell -NoProfile -ExecutionPolicy Bypass -File tools/studio_capture/keep_display_on.ps1 -Check
   ```

   `-Check` should report `display_required=True` while a holder is running. The Claude app's keep-awake prevents system sleep only, not display-off. The owner can remove the cause by changing **Settings > System > Power & battery > Screen and sleep > "Turn my screen off after"** on AC power to *Never*.

2. If you need video, don't launch your duplicate minimized. Either launch it normally or un-minimize it once before the first `video_capture`. `-WindowStyle Hidden` is fine for screenshots. To un-minimize without taking focus, call `ShowWindow(hwnd, 4)` (SW_SHOWNOACTIVATE) on your own window handle.

3. For gameplay-speed review (for example, Niagara sheet handoffs), an unfocused window opened after the flag change records at full speed, so no focus turn is needed. If a window has been unfocused for over an hour, or was opened before the change, the RenderStepped check below reads about 15. In that case, restart your duplicate. Alternatively, take a `studio:control` turn and focus only your own window for a moment to restart its hour.

4. Before capturing, check that the target renders:

   ```lua
   -- execute_luau, datamodel Client (Play) or Edit
   local RS = game:GetService("RunService"); local n = 0
   local c = RS.RenderStepped:Connect(function() n += 1 end); task.wait(1); c:Disconnect(); return n
   ```

   About 60 means focused, about 15 means unfocused but working, and 0 means the display is asleep. In the last case don't call capture. Wake the display, or start the helper, and wait for `Popping skip render state` in the Studio log.

## Recovering a stuck capture

- If a start timed out, fix its cause first: wake the display or un-minimize the window. If the start then completes, stop it normally and you get a file. Otherwise call stop once to cancel it. Studio logs `Start failed` and the next start begins cleanly.
- If the proxy drops after a timeout, call `list_roblox_studios` again and retarget by `studio_id`. Never kill `StudioMCP.exe` or another agent's Studio window.

## Where files go

- Video: `%LOCALAPPDATA%\Roblox\tmp-capture-storage\mcp\<GUID>\` contains `manifest.json` (duration, size, `encoded_frame_count`, `observed_capture_drops`), `pts.json` (frame times) and `wob-<pid><n>.mp4`. Studio clears this folder, so copy recordings you need to `D:\Roblox\SuperheroPets\` straight away.
- Screenshots are cached in `%LOCALAPPDATA%\Roblox\tmp-capture-storage\wob-<pid><n>` (PNG data without an extension) and also returned inline.
- Studio log: `%LOCALAPPDATA%\Roblox\logs\*_Studio_*_last.log`. Search for `VideoScreenCaptureService`, `CaptureEngine` and `RenderSchedulerState`.
- Claude Code's MCP client log: `%LOCALAPPDATA%\claude-cli-nodejs\Cache\<project>\mcp-logs-Roblox-Studio\*.jsonl`.
