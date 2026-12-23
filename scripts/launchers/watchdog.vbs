Option Explicit
' FDE Watchdog launcher: hidden window (0) + wait on return (True) + propagate real exit code.
' Waiting keeps wscript.exe alive until pwsh exits, so Task Scheduler MultipleInstancesPolicy=IgnoreNew
' and LastTaskResult work for real. Root is resolved relative to scripts\launchers\ so path moves never break it.
Dim fso, sh, scriptsDir, pwshExe, rc
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
scriptsDir = fso.GetParentFolderName(fso.GetParentFolderName(WScript.ScriptFullName))
pwshExe = "C:\Program Files\PowerShell\7\pwsh.exe"
If Not fso.FileExists(pwshExe) Then pwshExe = "pwsh"
rc = sh.Run("""" & pwshExe & """ -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & scriptsDir & "\watchdog.ps1""", 0, True)
WScript.Quit rc
