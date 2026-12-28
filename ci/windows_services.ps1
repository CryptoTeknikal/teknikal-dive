$ErrorActionPreference = "Stop"
$out = "$env:RUNNER_TEMP\dive-voice"
New-Item $out -ItemType Directory -Force | Out-Null
$services = "api.groq.com", "api.elevenlabs.io"

$certificate = New-SelfSignedCertificate -DnsName $services -CertStoreLocation Cert:\LocalMachine\My -KeyExportPolicy Exportable
$password = ConvertTo-SecureString "dive" -AsPlainText -Force
Export-PfxCertificate $certificate "$out\services.pfx" -Password $password | Out-Null
Import-PfxCertificate "$out\services.pfx" Cert:\LocalMachine\Root -Password $password | Out-Null
& "$env:ProgramFiles\Git\usr\bin\openssl.exe" pkcs12 -in "$out\services.pfx" -passin pass:dive -nodes -out "$out\services.pem"
if ($LASTEXITCODE) { throw "openssl failed ($LASTEXITCODE)" }

$hosts = "$env:SystemRoot\System32\drivers\etc\hosts"
$services | ForEach-Object { Add-Content $hosts "127.0.0.1 $_" }
ipconfig /flushdns | Out-Null

powershell -NoProfile -Command @"
Add-Type -AssemblyName System.Speech
`$voice = New-Object System.Speech.Synthesis.SpeechSynthesizer
`$format = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo 48000, Sixteen, Mono
`$voice.SetOutputToWaveFile('$out\spoken.wav', `$format)
`$voice.Speak('Fill in the form and then send it please')
`$voice.Dispose()
"@
if ($LASTEXITCODE) { throw "No speech to test with" }
