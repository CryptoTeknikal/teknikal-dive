$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
$version = (Get-Content VERSION).Trim()
$app = "dist\windows"

function Newest($pattern) { Get-Item $pattern -ErrorAction Ignore | Sort-Object FullName | Select-Object -Last 1 }
function Run($command) {
  & $command @args
  if ($LASTEXITCODE) { throw "$command failed ($LASTEXITCODE)" }
}

windows\webview2.ps1
Remove-Item $app -Recurse -Force -ErrorAction Ignore
New-Item $app -ItemType Directory | Out-Null

$kit = Newest "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\rc.exe"
$headers = Newest "${env:ProgramFiles(x86)}\Windows Kits\10\Include\10.*"
$numbers = ($version -replace "\.", ",") + ",0"
$resources = "$PWD\dist\app.res"
Set-Content dist\version.h "#define DIVE_NUMBERS $numbers", "#define DIVE_VERSION `"$version`""
Run $kit.FullName /nologo /i "$headers\um" /i "$headers\shared" /i dist /fo $resources windows\app.rc

$flags = "-c", "release", "--product", "TeknikalDive", "-Xlinker", $resources, "-Xlinker", "/MANIFEST:NO"
Run swift build @flags
$built = swift build @flags --show-bin-path
Copy-Item "$built\TeknikalDive.exe", VERSION, LICENSE $app
Copy-Item windows\pages $app -Recurse
Copy-Item .webview2\package\LICENSE.txt "$app\LICENSE-WebView2.txt"

$studio = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
$dumpbin = Newest "$studio\VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe"
$folders = @(
  (Split-Path (Get-Command swiftCore.dll).Source)
  (Newest "$studio\VC\Redist\MSVC\14*\x64\Microsoft.VC*.CRT").FullName
)
$waiting = [Collections.Generic.Queue[string]]::new()
$waiting.Enqueue("$app\TeknikalDive.exe")
while ($waiting.Count) {
  $needed = & $dumpbin.FullName /nologo /dependents $waiting.Dequeue() | ForEach-Object { $_.Trim() } | Where-Object { $_ -like "*.dll" }
  foreach ($name in $needed) {
    if (Test-Path "$app\$name") { continue }
    $found = $folders | ForEach-Object { "$_\$name" } | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $found) { continue }
    Copy-Item $found $app
    $waiting.Enqueue("$app\$name")
  }
}
if (-not (Test-Path "$app\swiftCore.dll")) { throw "Swift's own files are missing" }

$webview = "dist\MicrosoftEdgeWebview2Setup.exe"
Invoke-WebRequest "https://go.microsoft.com/fwlink/p/?LinkId=2124703" -OutFile $webview
$signature = Get-AuthenticodeSignature $webview
if ($signature.Status -ne "Valid" -or $signature.SignerCertificate.Subject -notlike "*O=Microsoft Corporation*") {
  throw "The WebView2 installer is not signed by Microsoft"
}
Run "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" /Qp "/DVersion=$version" windows\installer.iss
Get-Item dist\Teknikal-Dive-Setup.exe | Select-Object Name, Length
