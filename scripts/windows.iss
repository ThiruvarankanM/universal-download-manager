[Setup]
AppId=io.github.thiruvarankanm.udm
AppName=Universal Download Manager
AppVersion={#UDMVersion}
DefaultDirName={localappdata}\Programs\Universal Download Manager
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=UDM-Windows-x64-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\UDMDesktop.exe
CloseApplications=no
[Files]
Source: "..\target\windows\UDMDesktop\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "..\target\release\udm.exe"; DestDir: "{app}"; Flags: ignoreversion
[Icons]
Name: "{userprograms}\Universal Download Manager"; Filename: "{app}\UDMDesktop.exe"
[Run]
Filename: "{app}\UDMDesktop.exe"; Description: "Launch Universal Download Manager"; Flags: postinstall nowait skipifsilent
