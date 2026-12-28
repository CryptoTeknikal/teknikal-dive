[Setup]
AppId={{6F1C6C0B-6E0E-4B4F-9B58-7C2D1D0B8A11}
AppName=Teknikal Dive
AppVersion={#Version}
AppPublisher=Crypto Teknikal
AppPublisherURL=https://github.com/CryptoTeknikal/teknikal-dive
DefaultDirName={localappdata}\Programs\Teknikal Dive
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
DisableDirPage=yes
DisableReadyPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.22000
SetupIconFile=icon.ico
UninstallDisplayIcon={app}\TeknikalDive.exe
OutputDir=..\dist
OutputBaseFilename=Teknikal-Dive-Setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force

[InstallDelete]
Type: filesandordirs; Name: "{app}\pages"

[Files]
Source: "..\dist\windows\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
Source: "..\dist\MicrosoftEdgeWebview2Setup.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall; Check: NeedsWebView

[Icons]
Name: "{userprograms}\Teknikal Dive"; Filename: "{app}\TeknikalDive.exe"

[Run]
Filename: "{tmp}\MicrosoftEdgeWebview2Setup.exe"; Parameters: "/silent /install"; StatusMsg: "Installing Microsoft Edge WebView2..."; Check: NeedsWebView
Filename: "{app}\TeknikalDive.exe"; Description: "Open Teknikal Dive"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/f /im TeknikalDive.exe"; Flags: runhidden; RunOnceId: "Close"

[Code]
const
  WebView = 'Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}';

function NeedsWebView: Boolean;
var
  Version: String;
begin
  Result := not (RegQueryStringValue(HKLM, 'SOFTWARE\WOW6432Node\' + WebView, 'pv', Version)
    or RegQueryStringValue(HKCU, 'Software\' + WebView, 'pv', Version));
end;
