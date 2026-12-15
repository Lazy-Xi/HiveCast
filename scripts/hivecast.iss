[Setup]
AppId=icu.lazyxi.hivecast
AppName=HiveCast
AppVersion={#AppVer}
VersionInfoVersion={#GetVersionNumbersString(ReleaseDir + "\hivecast.exe")}
AppPublisher=Lazy-Xi
AppPublisherURL=https://github.com/Lazy-Xi/HiveCast
DefaultDirName={localappdata}\Programs\HiveCast
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\hivecast.exe
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{userprograms}\HiveCast"; Filename: "{app}\hivecast.exe"
Name: "{userdesktop}\HiveCast"; Filename: "{app}\hivecast.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\hivecast.exe"; Description: "{cm:LaunchProgram,HiveCast}"; Flags: nowait postinstall skipifsilent
