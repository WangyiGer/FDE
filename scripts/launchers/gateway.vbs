Option Explicit
' FDE Gateway launch entry (kept for compatibility with scripts\open-workbench.ps1 / manual runs):
' Always ask Task Scheduler to run OpenClaw Gateway. IgnoreNew makes repeated calls idempotent.
' Never run gateway.cmd directly via non-waiting VBS: --task-supervisor must be owned by Task Scheduler.
Dim sh, rc
Set sh = CreateObject("WScript.Shell")
rc = sh.Run("schtasks.exe /run /tn ""OpenClaw Gateway""", 0, True)
WScript.Quit rc
