Option Explicit
' FDE Backup Verify launcher: full SHA256 verification once daily, real exit code returned.
Dim fso, sh, scriptsDir, pwshExe, rc
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
scriptsDir = fso.GetParentFolderName(fso.GetParentFolderName(WScript.ScriptFullName))
pwshExe = "C:\Program Files\PowerShell\7\pwsh.exe"
If Not fso.FileExists(pwshExe) Then pwshExe = "pwsh"
rc = sh.Run("""" & pwshExe & """ -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & scriptsDir & "\verify-backup.ps1""", 0, True)
WScript.Quit rc
