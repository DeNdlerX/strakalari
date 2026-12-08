; Inno Setup script for Strakalari GUI Installer
; Generates a lightweight, single-click installer with no admin privileges required.

#define MyAppName "Strakalari"
; CI stamps the release version: ISCC /DMyAppVersion=1.2.3 (or 1.2.3-beta.1).
; Local builds fall back to the hardcoded version below.
#ifndef MyAppVersion
#define MyAppVersion "0.1.0"
#endif
#define MyAppPublisher "Strakalari"
#define MyAppExeName "Strakalari.exe"

[Setup]
AppId={{D94B0B7F-65C1-4D52-9A47-E30D6E26F22B}
AppName={#MyAppName}
AppVerName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
LicenseFile=LICENSE
; Install to Local AppData so no Administrator elevation (UAC prompt) is required
DefaultDirName={localappdata}\Programs\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputDir=output
OutputBaseFilename=Strakalari-Setup-{#MyAppVersion}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
ShowLanguageDialog=yes
CloseApplications=yes
RestartApplications=no
SetupIconFile=assets\icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}

[Languages]
Name: "czech"; MessagesFile: "compiler:Languages\Czech.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
; Shown on fresh installs only: on updates the existing HKCU Run value is
; left untouched instead of asking again.
Name: "autostart"; Description: "{cm:AutostartDesc}"; GroupDescription: "{cm:AutomationGroup}"; Check: IsFreshInstall

[CustomMessages]
english.AutostartDesc=Start Strakaláři automatically on Windows startup
english.AutomationGroup=Automation:
english.RemoveDataMsg=Do you also want to remove all user data (settings, credentials and cache)?%n%nChoose Yes for a complete removal, or No to keep your data for a later reinstall (the install folder with your data will remain in place).
english.RemoveBrowserMsg=From this version on, Strakaláři no longer needs a browser.%n%nThe Chromium browser downloaded by older versions (about 320 MB) is still in the app folder and can be removed. Remove it?
czech.AutostartDesc=Spustit Strakaláře automaticky při startu Windows
czech.AutomationGroup=Automatizace:
czech.RemoveDataMsg=Chcete také odstranit všechna uživatelská data (nastavení, přihlašovací údaje a mezipaměť)?%n%nZvolte Ano pro úplné odebrání, nebo Ne pro zachování dat pro případnou přeinstalaci (složka s daty zůstane na místě).
czech.RemoveBrowserMsg=Od této verze Strakaláři prohlížeč nepotřebují.%n%nProhlížeč Chromium stažený staršími verzemi (asi 320 MB) je stále ve složce aplikace a lze ho odstranit. Odstranit?

[Files]
; Flutter release bundle (flutter build windows --release):
; build\windows\x64\runner\Release\Strakalari.exe + flutter_windows.dll
; + data\ (flutter_assets, ICU data). The whole folder ships — the app
; is no longer a onefile exe (cf. dist\Strakalari.exe in the Python
; build). Unchanged names (Strakalari.exe, AppId, HKCU Run value) mean
; the Flutter build installs as an update over the Python one.
Source: "app\build\windows\x64\runner\Release\Strakalari.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "app\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "*.pdb,*.exp,*.lib,*.ilk,*.map"
; The Visual C++ runtime the Flutter exe and its plugins link against. A clean
; Windows (found in Windows Sandbox) does not have it, so ship it app-local.
; Sysnative: ISCC is 32-bit, and System32 would hand it the 32-bit DLLs.
Source: "{#GetEnv('SystemRoot')}\Sysnative\vcruntime140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#GetEnv('SystemRoot')}\Sysnative\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#GetEnv('SystemRoot')}\Sysnative\msvcp140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "config.example.json"; DestDir: "{app}"; Flags: ignoreversion
; NOTE: strava_blacklist.example.json is NOT seeded as a live file: the
; default blacklist is empty (the template is just "[]") and a missing
; blacklist already means "no bans". Old templates held a
; YOUR_BLACKLIST_EXAMPLE placeholder, which is still ignored if found.
Source: "strava_blacklist.example.json"; DestDir: "{app}"; Flags: ignoreversion
Source: "already_excused_lessons.example.json"; DestDir: "{app}"; DestName: "already_excused_lessons.json"; Flags: onlyifdoesntexist

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; AppUserModelID: "{#MyAppName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"; AppUserModelID: "{#MyAppName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon; AppUserModelID: "{#MyAppName}"

[Registry]
; Same mechanism the app itself reads/writes (HKCU Run value), so the
; in-app autostart toggle always reflects the installer task state.
; The task above is hidden on updates (Check: IsFreshInstall), so this
; entry only runs on fresh installs and never resets a changed setting.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "{#MyAppName}"; ValueData: """{app}\{#MyAppExeName}"" --minimized"; Tasks: autostart; Flags: uninsdeletevalue

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
var
  RemoveUserData: Boolean;

function IsFreshInstall(): Boolean;
begin
  { Update = exe already present in the target dir (which defaults to the
    previous install dir). False hides the autostart task, so the [Registry]
    entry is skipped and the current HKCU Run value survives the update —
    including a value the user later toggled in Settings. }
  Result := not FileExists(ExpandConstant('{app}\{#MyAppExeName}'));
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  NeedsRestart := False;
  Result := '';
  { The app runs as same-named processes (tray + UI child) with no
    Restart-Manager-aware windows, so CloseApplications alone cannot stop
    them and the install would fail with "unable to close applications".
    Ask politely first (WM_CLOSE lets the app flush caches), then force
    any stragglers — mirroring the uninstall step below. Result codes are
    intentionally ignored: no running instance is the common case. }
  Exec('taskkill.exe', '/T /IM Strakalari.exe', '', SW_HIDE,
    ewWaitUntilTerminated, ResultCode);
  Sleep(2000);
  Exec('taskkill.exe', '/F /T /IM Strakalari.exe', '', SW_HIDE,
    ewWaitUntilTerminated, ResultCode);
  { NOTE: no flet.exe sweep here on purpose. Killing by the generic
    flet.exe image name would also kill other vendors' Flet apps running
    on this machine. Only our own Strakalari.exe tree (above) is stopped;
    detached helpers of a previous install hold no install locks. }
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  BrowsersDir: String;
begin
  { Older versions downloaded Chromium (~320 MB) next to the exe; this one
    talks HTTP only and never uses it. Offered after the new files are in,
    so a failed install leaves the old version with its browser. Not user
    data, so /SUPPRESSMSGBOXES takes Yes. }
  if CurStep = ssPostInstall then
  begin
    BrowsersDir := ExpandConstant('{app}\browsers');
    if DirExists(BrowsersDir) and
       (SuppressibleMsgBox(CustomMessage('RemoveBrowserMsg'), mbConfirmation, MB_YESNO, IDYES) = IDYES) then
      DelTree(BrowsersDir, True, True, True);
  end;
end;

function IsUninstallSilent(): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if (CompareText(ParamStr(I), '/SILENT') = 0) or
       (CompareText(ParamStr(I), '/VERYSILENT') = 0) then
    begin
      Result := True;
      Break;
    end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  AppDir, FallbackDataDir: String;
  ResultCode: Integer;
begin
  if CurUninstallStep = usUninstall then
  begin
    { A running app or tray locks the exe and its data files, which ends the
      uninstall with "Some elements could not be removed". Stop it first
      (window and --minimized tray share the exe name). This step runs only
      after the uninstall was confirmed, so cancelling never kills the app. }
    Exec('taskkill.exe', '/F /T /IM Strakalari.exe', '', SW_HIDE,
      ewWaitUntilTerminated, ResultCode);
    { NOTE: no flet.exe sweep here on purpose — same reason as in
      PrepareToInstall above: the generic image name would also match
      other vendors' Flet apps. Only our own Strakalari.exe is stopped. }
    { Silent uninstalls never prompt: keep user data (non-destructive default). }
    if IsUninstallSilent() then
      RemoveUserData := False
    else
      { Default button is No so a click-through never wipes credentials. }
      RemoveUserData :=
        MsgBox(CustomMessage('RemoveDataMsg'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES;
    { The password key lives in Windows Credential Manager, which only the
      app itself can address: ask it to forget the key while its exe still
      exists (files are removed after this step). The Flutter app must
      handle the --forget-secrets CLI flag (delete its keystore/file keys
      and exit) — see docs/flutter-migration/phase-7-desktop.md. }
    if RemoveUserData and FileExists(ExpandConstant('{app}\{#MyAppExeName}')) then
      Exec(ExpandConstant('{app}\{#MyAppExeName}'), '--forget-secrets', '', SW_HIDE,
        ewWaitUntilTerminated, ResultCode);
  end
  else if CurUninstallStep = usPostUninstall then
  begin
    { The autostart entry points at the exe being removed; it would dangle
      after any uninstall, so it is always cleaned up (not user data). }
    RegDeleteValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'Strakalari');
    { Legacy Startup-folder shortcut from older installers dangles too. }
    DeleteFile(ExpandConstant('{userstartup}\Strakalari.lnk'));

    if RemoveUserData then
    begin
      { Standard per-user installs keep data inside the install dir itself
        (it is writable, so get_user_data_dir() returns it). Only known
        app files are deleted — never a wholesale DelTree of the install
        dir, since the user may have picked a non-empty folder. Inno removes
        the files it installed (exe, example JSONs) on its own. }
      AppDir := ExpandConstant('{app}');
      DeleteFile(AppDir + '\config.json');
      DeleteFile(AppDir + '\accounts.json');
      DeleteFile(AppDir + '\global.json');
      DeleteFile(AppDir + '\secret.key');
      DeleteFile(AppDir + '\bakalari_session.enc');
      DeleteFile(AppDir + '\data_cache.json');
      DeleteFile(AppDir + '\log.txt');
      DeleteFile(AppDir + '\log.txt.lock');
      DeleteFile(AppDir + '\update_cache.json');
      DelTree(AppDir + '\*.log', False, True, False);
      DeleteFile(AppDir + '\strava_blacklist.json');
      DeleteFile(AppDir + '\already_excused_lessons.json');
      DeleteFile(AppDir + '\already_excused_lessons.unconfirmed.json');
      DeleteFile(AppDir + '\instance.token');
      DeleteFile(AppDir + '\automation_history.jsonl');
      DeleteFile(AppDir + '\automation_history.jsonl.old');
      DeleteFile(AppDir + '\log.txt.old');
      DeleteFile(AppDir + '\console.log.old');
      { Quarantined corrupt files, config backups, atomic-write and lock leftovers. }
      { DeleteFile takes no wildcards: DelTree(..., False, True, False) deletes
        the matching files (never folders). }
      DelTree(AppDir + '\*.corrupt-*', False, True, False);
      DelTree(AppDir + '\*.bak', False, True, False);
      DelTree(AppDir + '\*.tmp*', False, True, False);
      DelTree(AppDir + '\*.lock', False, True, False);
      { Per-account data folders owned by the app. }
      DelTree(AppDir + '\accounts', True, True, True);
      { User-added school calendars owned by the app. }
      DelTree(AppDir + '\school_presets', True, True, True);
      { Chromium (~320 MB) that older versions downloaded next to the exe. }
      DelTree(AppDir + '\browsers', True, True, True);
      { Fallback data dir used when the install dir is read-only.
        Fully owned by the app, so the whole tree can go. }
      FallbackDataDir := ExpandConstant('{localappdata}\Strakalari');
      if CompareText(FallbackDataDir, AppDir) <> 0 then
        DelTree(FallbackDataDir, True, True, True);
      { Removes the install dir itself once the above emptied it.
        The running uninstaller files are deleted by Inno afterwards. }
      RemoveDir(AppDir);
    end;
  end;
end;
