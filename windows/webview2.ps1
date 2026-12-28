$ErrorActionPreference = "Stop"
$version = "1.0.4443.33"
$folder = Join-Path $PSScriptRoot "..\.webview2"
if (Test-Path "$folder\$version") { exit 0 }
$package = Join-Path ([IO.Path]::GetTempPath()) "webview2.zip"
Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$version/microsoft.web.webview2.$version.nupkg" -OutFile $package
$expected = "A570CB0767DB31C525040C4F889AA32CEDBD71FF92D5FC2E0E98B85F9530D44B"
if ((Get-FileHash $package -Algorithm SHA256).Hash -ne $expected) { throw "WebView2 $version is not the file it was" }
Remove-Item $folder -Recurse -Force -ErrorAction Ignore
Expand-Archive $package "$folder\package"
New-Item "$folder\$version" -ItemType Directory | Out-Null
