$ErrorActionPreference = "Stop"
$app = "$env:LOCALAPPDATA\Programs\Teknikal Dive"
$version = (Get-Content VERSION).Trim()

$setup = Start-Process dist\Teknikal-Dive-Setup.exe "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART" -Wait -PassThru
if ($setup.ExitCode) { throw "The installer failed ($($setup.ExitCode))" }
if ((Get-Item "$app\TeknikalDive.exe").VersionInfo.ProductVersion -ne $version) { throw "Not version $version" }
if (-not (Test-Path "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Teknikal Dive.lnk")) { throw "No Start menu entry" }

ci\desktop.ps1
python -m pip install --quiet --disable-pip-version-check pillow uiautomation
$env:PYTHONUTF8 = "1"
python ci\windows_e2e.py "$PWD\dist\shebang.exe"
$isWorking = $LASTEXITCODE -eq 0

Start-Process "$app\unins000.exe" "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART" -Wait
Start-Sleep 3
if (Test-Path "$app\TeknikalDive.exe") { throw "The uninstaller left the app behind" }
if (-not $isWorking) { exit 1 }
"Installer and app: passed"
