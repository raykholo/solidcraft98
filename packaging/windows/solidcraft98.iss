; SolidCraft 98 for Windows: the setup program. Inno Setup 6.7 or newer.
;
;   ISCC /DVersion=1.4.0 /DExe=C:\out\SolidCraft98.exe /DArt=C:\art /OC:\dist solidcraft98.iss
;
; build.ps1 beside this file draws the pictures and then does just that.
;
; It installs for one person, with no administrator. The sample parts go to
; Documents\SolidCraft 98, because that's where the Open dialog starts, and only
; the ones that aren't there yet: a sample is for changing, and neither an
; upgrade nor an uninstall touches the changed one.

#ifndef Version
  #error Say which version: /DVersion=1.4.0
#endif
#ifndef Exe
  #error Say where the program is: /DExe=...\SolidCraft98.exe
#endif
#ifndef Art
  #error Say where art.py put the pictures: /DArt=...
#endif

#define Name "SolidCraft 98"
#define Publisher "SolidCraft 98 project"
#define Url "https://github.com/raykholo/solidcraft98"

; One picture for each display size, 100 to 200 %. A missing one stops the build.
#define Side(str Mode) Art + "\side-" + Mode + "-202.png," + Art + "\side-" + Mode + "-269.png," + Art + "\side-" + Mode + "-336.png," + Art + "\side-" + Mode + "-403.png," + Art + "\side-" + Mode + "-430.png"
#define Small(str Mode) Art + "\small-" + Mode + "-58.png," + Art + "\small-" + Mode + "-77.png," + Art + "\small-" + Mode + "-97.png," + Art + "\small-" + Mode + "-116.png," + Art + "\small-" + Mode + "-124.png"

[Setup]
; Never change the AppId: it's how an upgrade finds the version before it.
AppId={{6B0E4C1D-98A5-4F27-9C38-5D1F0A98C0DE}
AppName={#Name}
AppVersion={#Version}
AppPublisher={#Publisher}
AppPublisherURL={#Url}
AppSupportURL={#Url}/issues
AppUpdatesURL={#Url}/releases/latest
AppCopyright=Copyright (c) 2026 SolidCraft 98 contributors. MIT License.
VersionInfoVersion={#Version}
VersionInfoProductVersion={#Version}
VersionInfoProductTextVersion={#Version}
VersionInfoProductName={#Name}
VersionInfoCompany={#Publisher}
VersionInfoDescription={#Name} Setup
VersionInfoOriginalFileName=SolidCraft98-{#Version}-Setup.exe
OutputBaseFilename=SolidCraft98-{#Version}-Setup
SourceDir=..\..
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\{#Name}
DisableProgramGroupPage=yes
DisableWelcomePage=no
LicenseFile=LICENSE
ShowLanguageDialog=auto
CloseApplications=yes
RestartApplications=no
UninstallDisplayName={#Name}
UninstallDisplayIcon={app}\SolidCraft98.ico
Compression=lzma2/max
SolidCompression=yes
SetupIconFile={#Art}\setup.ico
WizardStyle=modern dynamic
WizardImageFile={#Side("light")}
WizardImageFileDynamicDark={#Side("dark")}
WizardSmallImageFile={#Small("light")}
WizardSmallImageFileDynamicDark={#Small("dark")}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "german"; MessagesFile: "compiler:Languages\German.isl"

[Messages]
english.WelcomeLabel2=This will install [name/ver]: parametric CAD, the way it would have been written in 1999. Sketch, extrude, revolve, drill, and export for a 3D printer.%n%nIt is installed for you only, so no administrator is needed. Designs you already have stay as they are.
german.WelcomeLabel2=Installiert wird [name/ver]: parametrisches CAD, wie man es 1999 geschrieben hätte. Skizzieren, extrudieren, drehen, bohren und für den 3D-Drucker exportieren.%n%nDie Installation gilt nur für Ihr Benutzerkonto und braucht keinen Administrator. Vorhandene Konstruktionen bleiben, wie sie sind.%n%nDas Programm selbst spricht Englisch.
english.FinishedLabel=[name] is installed, and it is in the Start menu.%n%nTo see a finished part, choose File, Open in the program, and then the folder "SolidCraft 98" in your documents. The sample parts are yours to change.
german.FinishedLabel=[name] ist installiert und steht im Startmenü.%n%nEin fertiges Teil öffnen Sie im Programm mit File, Open und dann im Ordner "SolidCraft 98" in Ihren Dokumenten. Die Beispielteile dürfen Sie gern ändern.
english.ConfirmUninstall=Remove %1 from this computer?%n%nYour parts stay, and so do the sample parts in your documents.
german.ConfirmUninstall=%1 von diesem Computer entfernen?%n%nIhre Teile bleiben erhalten, auch die Beispielteile in Ihren Dokumenten.

[CustomMessages]
english.DesktopShortcut=Put a shortcut on the &desktop
german.DesktopShortcut=Verknüpfung auf den &Desktop legen
english.Shortcuts=Shortcuts:
german.Shortcuts=Verknüpfungen:
english.OpenNow=Open SolidCraft 98 now
german.OpenNow=SolidCraft 98 jetzt öffnen
english.ShortcutHint=Parametric CAD, the way it would have been written in 1999
german.ShortcutHint=Parametrisches CAD, wie man es 1999 geschrieben hätte
english.SampleParts=Sample parts (only those not there yet):
german.SampleParts=Beispielteile (nur die, die noch fehlen):
english.StillOpen=SolidCraft 98 is still open, so it can't be removed yet.%n%nSave your part, close SolidCraft 98, and then choose Retry.
german.StillOpen=SolidCraft 98 ist noch geöffnet und kann deshalb nicht entfernt werden.%n%nSpeichern Sie Ihr Teil, schließen Sie SolidCraft 98 und wählen Sie dann Wiederholen.

[Tasks]
Name: "desktop"; Description: "{cm:DesktopShortcut}"; GroupDescription: "{cm:Shortcuts}"; Flags: unchecked

[Files]
Source: "{#Exe}"; DestDir: "{app}"; DestName: "SolidCraft98.exe"; Flags: ignoreversion
Source: "{#Art}\setup.ico"; DestDir: "{app}"; DestName: "SolidCraft98.ico"; Flags: ignoreversion
Source: "packaging\windows\README.TXT"; DestDir: "{app}"; Flags: ignoreversion
Source: "LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "NOTICE"; DestDir: "{app}"; Flags: ignoreversion
Source: "samples\*"; DestDir: "{userdocs}\{#Name}"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "{#Art}\folder.ico"; Flags: dontcopy
Source: "{#Art}\stop.ico"; Flags: dontcopy

[Icons]
Name: "{userprograms}\{#Name}"; Filename: "{app}\SolidCraft98.exe"; WorkingDir: "{userdocs}"; IconFilename: "{app}\SolidCraft98.ico"; Comment: "{cm:ShortcutHint}"
Name: "{userdesktop}\{#Name}"; Filename: "{app}\SolidCraft98.exe"; WorkingDir: "{userdocs}"; IconFilename: "{app}\SolidCraft98.ico"; Comment: "{cm:ShortcutHint}"; Tasks: desktop

[Run]
Filename: "{app}\SolidCraft98.exe"; WorkingDir: "{userdocs}"; Description: "{cm:OpenNow}"; Flags: postinstall nowait skipifsilent

[Code]
procedure OwnIcon(const Image: TBitmapImage; const FileName: String; const Sizes: TArrayOfInteger);
begin
  ExtractTemporaryFile(FileName);
  if not InitializeBitmapImageFromIcon(Image, ExpandConstant('{tmp}\') + FileName, clNone, Sizes) then
    RaiseException('Cannot show the picture ' + FileName);
end;

{ The two pictures that no [Setup] line can change: the folder on the page that
  asks for one, and the sign beside an error on the page before copying. }
procedure InitializeWizard;
begin
  OwnIcon(WizardForm.SelectDirBitmapImage, 'folder.ico', [32, 48, 64]);
  OwnIcon(WizardForm.PreparingErrorBitmapImage, 'stop.ico', [16, 32]);
end;

{ The last page before copying says every folder that gets something. }
function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo,
  MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := MemoDirInfo + NewLine + NewLine +
    CustomMessage('SampleParts') + NewLine + Space + ExpandConstant('{userdocs}\{#Name}');
  if MemoTasksInfo <> '' then
    Result := Result + NewLine + NewLine + MemoTasksInfo;
end;

{ A running program's file can't be opened for writing. }
function IsOpen(const FileName: String): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  if not FileExists(FileName) then
    Exit;
  try
    F := TFileStream.Create(FileName, fmOpenReadWrite or fmShareExclusive);
    F.Free;
  except
    Result := True;
  end;
end;

{ Setup asks to close a running copy by itself. The uninstaller has to be told. }
function InitializeUninstall: Boolean;
begin
  Result := True;
  while IsOpen(ExpandConstant('{app}\SolidCraft98.exe')) do
    if SuppressibleMsgBox(CustomMessage('StillOpen'), mbError, MB_RETRYCANCEL, IDCANCEL) <> IDRETRY then begin
      Result := False;
      Exit;
    end;
end;
