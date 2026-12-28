$rules = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"
New-Item $rules -Force | Out-Null
Set-ItemProperty $rules HideFirstRunExperience 1 -Type DWord
$wsl = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\wsl.exe"
New-Item $wsl -Force | Out-Null
Set-ItemProperty $wsl Debugger "$env:SystemRoot\System32\systray.exe"
Stop-Process -Name wsl, WWAHost, CloudExperienceHostBroker, UserOOBEBroker -Force -ErrorAction Ignore
