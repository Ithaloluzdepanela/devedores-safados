; Inno Setup script for Devedores Safados
; Compile with: "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" setup.iss

#define MyAppName "Devedores Safados"
#define MyAppVersion "1.0.2"
#define MyAppPublisher "Ithalo Santana"
#define MyAppExeName "devedores_safados.exe"
#define MyAppId "{{A1B2C3D4-5E6F-4A7B-8C9D-EF0123456789}"

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
VersionInfoVersion={#MyAppVersion}

; Per-user install (no UAC prompt). Like VS Code, Discord, etc.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
DefaultDirName={localappdata}\Programs\DevedoresSafados
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
DisableDirPage=auto
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}

ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

Compression=lzma2/ultra64
SolidCompression=yes
LZMAUseSeparateProcess=yes

WizardStyle=modern
WizardSizePercent=110
ShowLanguageDialog=no

OutputDir=output
OutputBaseFilename=devedores-safados-setup-v{#MyAppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Tasks]
Name: "desktopicon"; Description: "Criar atalho na &área de trabalho"; GroupDescription: "Atalhos adicionais:"
Name: "quicklaunchicon"; Description: "Criar atalho no menu Iniciar"; GroupDescription: "Atalhos adicionais:"; Flags: checkedonce

[Files]
Source: "..\build\windows\x64\runner\Release\{#MyAppExeName}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\windows\x64\runner\Release\*.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\windows\x64\runner\Release\data\*"; DestDir: "{app}\data"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: quicklaunchicon
Name: "{group}\Desinstalar {#MyAppName}"; Filename: "{uninstallexe}"; Tasks: quicklaunchicon
Name: "{userdesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Abrir {#MyAppName}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Banco local — pergunta antes via [Code] se quer apagar.
Type: filesandordirs; Name: "{userappdata}\devedores_safados"

[Code]
function InitializeUninstall(): Boolean;
var
  Resp: Integer;
begin
  Result := True;
  Resp := MsgBox(
    'Deseja apagar tamb' + #233 + 'm o banco de dados local com pessoas e d' + #237 + 'vidas?' + #13#10 + #13#10 +
    'Sim = apaga tudo.' + #13#10 +
    'N' + #227 + 'o = mant' + #233 + 'm o banco para uma futura reinstala' + #231 + #227 + 'o.',
    mbConfirmation, MB_YESNO);
  if Resp = IDNO then
  begin
    // Cancela o UninstallDelete do banco
    DelTree(ExpandConstant('{userappdata}\devedores_safados_keep_marker'), True, True, True);
  end;
end;
