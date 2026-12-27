#ifndef AppVersion
  #error AppVersion is required
#endif
#ifndef PayloadDir
  #error PayloadDir is required
#endif
#ifndef OutputDir
  #error OutputDir is required
#endif
#ifndef AppNumericVersion
  #error AppNumericVersion is required
#endif
; WithVoice: the installer for people who test voice typing (package.ps1 -WithVoice).
#ifdef WithVoice
  #define SetupName "voice-test-setup"
#else
  #define SetupName "setup"
#endif

[Setup]
; New machine-wide identity; the older per-user pad keeps its own uninstaller.
AppId={{36AC730E-43BC-4D6B-B6BB-38F712E24BF7}
AppName=NepType
AppVersion={#AppVersion}
VersionInfoVersion={#AppNumericVersion}
AppPublisher=NepType
AppPublisherURL=https://neptype.com
AppSupportURL=https://github.com/anuphunt/nep-type/issues
AppUpdatesURL=https://neptype.com/windows/
DefaultDirName={autopf}\NepType
UsePreviousAppDir=yes
DefaultGroupName=NepType
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
MinVersion=10.0
OutputDir={#OutputDir}
OutputBaseFilename=NepType-{#AppVersion}-windows-x64-{#SetupName}
SetupIconFile=..\neptype.ico
UninstallDisplayIcon={app}\NepType.exe
LicenseFile={#PayloadDir}\LICENSE.txt
InfoBeforeFile={#PayloadDir}\README.txt
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=no
RestartApplications=no
SetupMutex=Global\NepType.Installer

[Files]
Source: "{#PayloadDir}\NepType.exe"; DestDir: "{app}"; Flags: ignoreversion restartreplace uninsrestartdelete
Source: "{#PayloadDir}\NepTypeEngine.dll"; DestDir: "{app}"; Flags: ignoreversion restartreplace uninsrestartdelete
Source: "{#PayloadDir}\keyboard\NepTypeTsf.dll"; DestDir: "{app}\keyboard-payload"; Flags: ignoreversion
; Same bytes as the pad's engine (package.ps1 copies one build to both); naming the same
; Source lets Inno Setup store each file once in the installer.
Source: "{#PayloadDir}\NepTypeEngine.dll"; DestDir: "{app}\keyboard-payload"; Flags: ignoreversion
; The ~290 MB dictionary pack, stored once: the pad's engine and both keyboards' engines map it.
Source: "{#PayloadDir}\neptype.pack"; DestDir: "{app}"; Flags: ignoreversion restartreplace uninsrestartdelete
Source: "{#PayloadDir}\neptype.pack"; DestDir: "{app}\keyboard-payload"; Flags: ignoreversion
; The 32-bit keyboard and its engine, for 32-bit apps such as 32-bit Word.
Source: "{#PayloadDir}\keyboard\NepTypeTsf32.dll"; DestDir: "{app}\keyboard-payload"; Flags: ignoreversion
Source: "{#PayloadDir}\keyboard\NepTypeEngine32.dll"; DestDir: "{app}\keyboard-payload"; Flags: ignoreversion
#ifdef WithVoice
Source: "{#PayloadDir}\keyboard\NepTypeVoice.exe"; DestDir: "{app}\keyboard-payload"; Flags: ignoreversion
Source: "{#PayloadDir}\keyboard\neptype_voice.dll"; DestDir: "{app}\keyboard-payload"; Flags: ignoreversion
Source: "{#PayloadDir}\keyboard\libcactus.dll"; DestDir: "{app}\keyboard-payload"; Flags: ignoreversion
Source: "{#PayloadDir}\keyboard\voice-model.bin"; DestDir: "{app}\keyboard-payload"; Flags: ignoreversion
Source: "{#PayloadDir}\licenses\voice\*"; DestDir: "{app}\licenses\voice"; Flags: ignoreversion
#endif
Source: "{#PayloadDir}\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#PayloadDir}\THIRD_PARTY_NOTICES.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#PayloadDir}\README.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#PayloadDir}\dictionaries\*"; DestDir: "{app}\dictionaries"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#PayloadDir}\NepTypeKeyboardSetup.exe"; DestDir: "{app}"; Flags: ignoreversion uninsrestartdelete
#if FileExists(AddBackslash(PayloadDir) + "WinSparkle.dll")
; In-app updates for the pad only; the keyboard payload never loads it.
Source: "{#PayloadDir}\WinSparkle.dll"; DestDir: "{app}"; Flags: ignoreversion restartreplace uninsrestartdelete
#endif

#ifdef WithVoice
[Registry]
; A crash report of the voice helper could hold speech or text, so Windows makes none.
Root: HKLM64; Subkey: "SOFTWARE\Microsoft\Windows\Windows Error Reporting\ExcludedApplications"; ValueType: dword; ValueName: "NepTypeVoice.exe"; ValueData: 1; Flags: uninsdeletevalue
#else
[InstallDelete]
; This version has no voice typing, and an earlier test version may have.
Type: files; Name: "{app}\keyboard-payload\NepTypeVoice.exe"
Type: files; Name: "{app}\keyboard-payload\neptype_voice.dll"
Type: files; Name: "{app}\keyboard-payload\libcactus.dll"
Type: files; Name: "{app}\keyboard-payload\voice-model.bin"
Type: filesandordirs; Name: "{app}\licenses\voice"
#endif

[Icons]
Name: "{autoprograms}\NepType"; Filename: "{app}\NepType.exe"; WorkingDir: "{app}"

[Tasks]
Name: enableaccount; Description: "Make the NepType keyboard available for my Windows account (keeps my default keyboard)"; Check: IsFreshKeyboard

[Run]
Filename: "{app}\NepType.exe"; Description: "Open NepType"; Flags: nowait postinstall skipifsilent unchecked

[Code]
const
  LegacyUninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{5E4BC5AE-0272-4601-9D59-3018815A456C}_is1';
  KeyboardRegistry = 'Software\Classes\CLSID\{B6A68F96-5819-4B7F-8569-A11590D12001}\InprocServer32';
  PadWindowClass = 'NepTypePrototypeWindow';
  PadQuitMessage = $8015; { WM_APP + 21, neptype::updater::quitMessage in pad_updater.hpp }
  StartupRunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  StartupApprovedKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';
var
  KeyboardPending, KeyboardPrepared, KeyboardWasRegistered, KeyboardRestart, SetupFailed: Boolean;
  KeyboardToken, TemporaryHelper, RollbackHelper: String;

{ The pad's in-app update runs this installer with /SILENT ... /RELAUNCH=1
  (landing-page/windows-appcast.mjs) and closes itself; reopen it afterwards. }
function RelaunchAfterUpdate: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:relaunch|0}') = '1');
end;

function IsWindowVisible(Wnd: HWND): Integer; { Win32 BOOL: 0 when hidden }
  external 'IsWindowVisible@user32.dll stdcall';

{ A pad that Windows started at sign-in runs hidden in the notification area.
  Ask it to exit (it saves the draft first) so its files can be replaced or
  removed. A pad window the user has open is left alone, as before. }
procedure CloseBackgroundPad;
var Wnd: HWND; Tries: Integer;
begin
  Tries := 0;
  Wnd := FindWindowByClassName(PadWindowClass);
  while (Wnd <> 0) and (IsWindowVisible(Wnd) = 0) and (Tries < 50) do begin
    PostMessage(Wnd, PadQuitMessage, 0, 0);
    Sleep(100);
    Tries := Tries + 1;
    Wnd := FindWindowByClassName(PadWindowClass);
  end;
end;

function IsFreshKeyboard: Boolean;
begin
  Result := not KeyboardWasRegistered;
end;

function InitializeSetup: Boolean;
begin
  KeyboardWasRegistered := RegKeyExists(HKLM64, KeyboardRegistry);
  Result := True;
end;

function RunHelper(const Helper, Parameters: String; var Code: Integer): Boolean;
begin
  Code := -1;
  Result := Exec(Helper, Parameters, '', SW_HIDE, ewWaitUntilTerminated, Code);
  Log(Format('Keyboard helper: %s; exit %d', [Parameters, Code]));
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var Code: Integer;
begin
  Result := '';
  if RegKeyExists(HKCU, LegacyUninstallKey) then begin
    Result := 'An older per-user NepType typing pad is installed. Remove that copy through Windows Settings > Apps first, then run this installer again. Your draft and spelling preferences are kept in your user account. The new installer will not run a user-writable uninstaller with administrator rights.';
    Exit;
  end;
  CloseBackgroundPad;
  ExtractTemporaryFile('NepTypeKeyboardSetup.exe');
  TemporaryHelper := ExpandConstant('{tmp}\NepTypeKeyboardSetup.exe');
  if not RunHelper(TemporaryHelper, 'probe ' + AddQuotes(ExpandConstant('{app}')), Code) or (Code <> 0) then
    Result := 'Keyboard setup cannot continue. Use native Windows x64 and a protected Program Files installation, and repair any conflicting keyboard registration first.';
  KeyboardWasRegistered := RegKeyExists(HKLM64, KeyboardRegistry);
end;

procedure BeginKeyboard;
var Code: Integer; Target: String;
begin
  SetupFailed := True;
  KeyboardPrepared := False;
  ExtractTemporaryFile('NepTypeTsf.dll');
  ExtractTemporaryFile('NepTypeEngine.dll');
  ExtractTemporaryFile('neptype.pack');
  ExtractTemporaryFile('NepTypeTsf32.dll');
  ExtractTemporaryFile('NepTypeEngine32.dll');
#ifdef WithVoice
  ExtractTemporaryFile('NepTypeVoice.exe');
  ExtractTemporaryFile('neptype_voice.dll');
  ExtractTemporaryFile('libcactus.dll');
  ExtractTemporaryFile('voice-model.bin');
#endif
  KeyboardToken := GetSHA256OfUnicodeString(ExpandConstant('{tmp}') + GetDateTimeString('yyyymmddhhnnsszzz', '-', ':'));
  KeyboardPending := True;
  if not RunHelper(TemporaryHelper,
    'begin ' + AddQuotes(ExpandConstant('{tmp}')) + ' "{#AppVersion}" ' + KeyboardToken + ' ' + AddQuotes(ExpandConstant('{app}\NepType.exe')), Code) or (Code <> 0) then
    RaiseException('Keyboard setup failed. The previous registration will be restored where possible; existing keyboard DLL folders are retained.');
  Target := GetIniString('setup', 'Target', '', ExpandConstant('{autopf}\NepType Keyboard\setup.ini'));
  RollbackHelper := AddBackslash(ExtractFileDir(Target)) + 'NepTypeKeyboardSetup.exe';
#ifdef TestRollback
  RaiseException('CI fixture: fail after keyboard registration to verify app and keyboard rollback.');
#endif
  KeyboardPrepared := True;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var Code: Integer;
begin
  { ssInstall propagates exceptions fatally, before app files change. Inno
    deliberately suppresses callback exceptions during/after file installation. }
  if CurStep = ssInstall then BeginKeyboard;
  if (CurStep = ssDone) and KeyboardPending and KeyboardPrepared then begin
    if not RunHelper(ExpandConstant('{app}\NepTypeKeyboardSetup.exe'), 'commit ' + KeyboardToken, Code) or (Code <> 0) then
      RaiseException('Keyboard setup could not commit. The previous registration will be restored where possible.');
    KeyboardPending := False;
    SetupFailed := False;
    if not KeyboardWasRegistered and WizardIsTaskSelected('enableaccount') then begin
      if not ExecAsOriginalUser(ExpandConstant('{app}\NepTypeKeyboardSetup.exe'), 'enable-user', '', SW_HIDE, ewWaitUntilTerminated, Code) or (Code <> 0) then begin
        Log('The keyboard is installed. This account must add/enable it in Windows language settings.');
        SuppressibleMsgBox('NepType is installed, but Windows did not add it to your keyboards.' + #13#10#13#10 +
          'Open NepType and click Keyboard setup to try again, or add it yourself: Settings > Time & language > Language & region, add Nepali, then under its Language options add NepType Nepali Keyboard.' + #13#10#13#10 +
          'Switch keyboards with Windows+Space.', mbInformation, MB_OK, IDOK);
      end;
    end;
    { Only after the keyboard upgrade has committed, as the signed-in user. }
    if RelaunchAfterUpdate then
      if not ExecAsOriginalUser(ExpandConstant('{app}\NepType.exe'), '', ExpandConstant('{app}'), SW_SHOWNORMAL, ewNoWait, Code) then
        Log('The updated pad could not be reopened; open NepType from Start.');
  end;
end;

procedure DeinitializeSetup;
var Code: Integer;
begin
  if KeyboardPending then begin
    if not FileExists(RollbackHelper) then RollbackHelper := TemporaryHelper;
    if not RunHelper(RollbackHelper, 'rollback ' + KeyboardToken, Code) or (Code <> 0) then
      Log('Keyboard rollback could not complete. The protected recovery journal and version folders were kept.');
  end;
end;

function GetCustomSetupExitCode: Integer;
begin
  Result := 0;
  if SetupFailed then Result := 8;
end;

function InitializeUninstall: Boolean;
var Code: Integer;
begin
  Result := RunHelper(ExpandConstant('{app}\NepTypeKeyboardSetup.exe'), 'probe', Code) and (Code = 0);
  if Result then CloseBackgroundPad;
  if not Result then
    SuppressibleMsgBox('Keyboard setup is missing or conflicts with another registration. Repair NepType before uninstalling; no installed files have been removed.', mbError, MB_OK, IDOK);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var Code: Integer;
begin
  if CurUninstallStep = usUninstall then begin
    if not RunHelper(ExpandConstant('{app}\NepTypeKeyboardSetup.exe'), 'uninstall', Code) or ((Code <> 0) and (Code <> 3010)) then
      RaiseException('The Windows keyboard could not be unregistered. Installed files were kept. Repair NepType and try again.');
    KeyboardRestart := Code = 3010;
  end;
  { Start with Windows is a per-account Run entry the pad created. }
  if CurUninstallStep = usPostUninstall then begin
    RegDeleteValue(HKCU, StartupRunKey, 'NepType');
    RegDeleteValue(HKCU, StartupApprovedKey, 'NepType');
  end;
end;

function UninstallNeedRestart: Boolean;
begin
  Result := KeyboardRestart;
end;
