$rules = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"
New-Item $rules -Force | Out-Null
Set-ItemProperty $rules HideFirstRunExperience 1 -Type DWord
Stop-Process -Name wsl, WWAHost, CloudExperienceHostBroker, UserOOBEBroker -Force -ErrorAction Ignore
