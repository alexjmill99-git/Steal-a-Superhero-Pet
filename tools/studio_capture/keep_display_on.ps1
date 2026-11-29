<#
Keeps the monitor from idling off while Studio capture work runs.

When Windows turns the display off (Power & battery > "Turn off my screen after", 10 minutes on AC
here), every Roblox Studio window enters "skip render state" at the same second, rendering stops,
and MCP screen_capture / video_capture hang until the 60 s "Request timed out".

This script holds a display-required power request (SetThreadExecutionState with
ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED) for as long as it runs. It changes no
setting: the request ends when the script exits or after -Minutes. It does not stop a manual lock
(Win+L) or a closed lid.

  powershell -ExecutionPolicy Bypass -File tools/studio_capture/keep_display_on.ps1 -Minutes 60
  powershell -ExecutionPolicy Bypass -File tools/studio_capture/keep_display_on.ps1 -Check
#>
param(
    [double] $Minutes = 60,
    [switch] $Check
)

Add-Type -ErrorAction SilentlyContinue @"
using System; using System.Runtime.InteropServices;
public static class StudioCaptureDisplay {
    [DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);
    [DllImport("powrprof.dll")] public static extern uint CallNtPowerInformation(int level, IntPtr inBuf, uint inLen, out uint outBuf, uint outLen);
    public static uint SystemExecutionState() { uint v; CallNtPowerInformation(16, IntPtr.Zero, 0, out v, 4); return v; }
}
"@

$ES_CONTINUOUS = [uint32]'0x80000000'
$ES_SYSTEM_REQUIRED = [uint32]1
$ES_DISPLAY_REQUIRED = [uint32]2

function Format-State([uint32] $v) {
    "0x{0:X8} display_required={1} system_required={2}" -f $v, [bool]($v -band $ES_DISPLAY_REQUIRED), [bool]($v -band $ES_SYSTEM_REQUIRED)
}

if ($Check) {
    "system execution state: " + (Format-State ([StudioCaptureDisplay]::SystemExecutionState()))
    return
}

$previous = [StudioCaptureDisplay]::SetThreadExecutionState($ES_CONTINUOUS -bor $ES_DISPLAY_REQUIRED -bor $ES_SYSTEM_REQUIRED)
if ($previous -eq 0) { throw 'SetThreadExecutionState failed' }
$until = (Get-Date).AddMinutes($Minutes)
"display held on until $($until.ToString('HH:mm:ss')) (pid $PID); system state " + (Format-State ([StudioCaptureDisplay]::SystemExecutionState()))
try {
    while ((Get-Date) -lt $until) { Start-Sleep -Seconds 30 }
} finally {
    [void][StudioCaptureDisplay]::SetThreadExecutionState($ES_CONTINUOUS)
    'display request released'
}
