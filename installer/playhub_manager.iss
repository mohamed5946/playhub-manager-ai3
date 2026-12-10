; ملف تثبيت Inno Setup لبرنامج PlayHub Manager.
; يبني البرنامج في C:\Program Files\PlayHub Manager مع أيقونة سطح المكتب
; وبرنامج إلغاء تثبيت في لوحة التحكم.
; واجهة المثبّت تحمل هوية البرنامج (خلفيته وأيقونته) — v1.3.4.
; v1.3.5: كل صفحات المعالج داكنة بهوية البرنامج (WizardStyle=modern dark
; + لون خلفية كحلي + صورة خلفية البرنامج) — لا صفحة بيضاء افتراضية.
; يتطلب Inno Setup 6.7.0+ (WizardBackColor / WizardBackImageFile).
; المثبّت غير موقَّع بشهادة (بدون Code Signing) — ستظهر نافذة SmartScreen
; لمرة واحدة عند أول تثبيت: «More info» ثم «Run anyway».

#define MyAppName "PlayHub Manager"
#define MyAppVersion "1.3.6"
#define MyAppPublisher "PlayHub"
#define MyAppExeName "playhub_manager.exe"

[Setup]
AppId={{7B2C4E91-4F1D-4C0E-9E51-1D8A3F6B2C10}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
DisableDirPage=no
OutputDir=output
OutputBaseFilename=PlayHub-Manager-Setup-1.3.6
Compression=lzma2/max
SolidCompression=yes
; هوية البرنامج على كل صفحات المعالج (v1.3.5): وضع داكن مفروض دائمًا
; (لا يتبع ثيم الويندوز)، خلفية كحلية #0B1534، وصورة خلفية البرنامج
; خلف كل الصفحات — الترحيب والترخيص والتثبيت والنهاية.
WizardStyle=modern dark
WizardBackColor=#0B1534
WizardImageBackColor=#0B1534
WizardBackImageFile=assets\wizard-back.bmp
SetupIconFile=..\assets\icon\playhub_icon.ico
WizardImageFile=assets\wizard-image.bmp
WizardSmallImageFile=assets\wizard-small.bmp
PrivilegesRequired=admin
ArchitecturesInstallIn64BitMode=x64
UninstallDisplayName={#MyAppName}
UninstallDisplayIcon={app}\{#MyAppExeName}
ChangesAssociations=no
LicenseFile=..\LICENSE.txt

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Files]
; كل محتويات مجلد الإصدار (البرنامج + مكتبات Flutter + sqlite3.dll + بيانات data/).
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "*.sha256"
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion isreadme
Source: "..\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent
