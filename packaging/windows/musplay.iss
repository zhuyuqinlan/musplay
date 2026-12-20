#ifndef Arch
  #define Arch "amd64"
#endif
#ifndef Version
  #define Version "1.0.4"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif

#if Arch == "arm64"
  #define ArchAllowed "arm64"
  #define ArchInstall "arm64"
#else
  #define ArchAllowed "x64compatible"
  #define ArchInstall "x64compatible"
#endif

#define AppName "Musplay"
#define AppExe "musplay.exe"

[Setup]
AppId={{6D3A9A7C-5F29-4E9B-9C3E-1B0C1D2E3F40}
AppName={#AppName}
AppVersion={#Version}
AppVerName={#AppName} {#Version}
AppPublisher=zhuyuqinlan
AppPublisherURL=https://github.com/zhuyuqinlan/musplay
AppSupportURL=https://github.com/zhuyuqinlan/musplay
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
OutputDir=..\..\dist
OutputBaseFilename=Musplay-{#Version}-windows-{#Arch}-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed={#ArchAllowed}
ArchitecturesInstallIn64BitMode={#ArchInstall}
PrivilegesRequired=lowest
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
VersionInfoVersion={#Version}.0
VersionInfoProductName={#AppName}
VersionInfoCompany=zhuyuqinlan


[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加快捷方式："; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "启动 {#AppName}"; Flags: nowait postinstall skipifsilent
