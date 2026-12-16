; DOOM 3 BFG VR: Fully Possessed - Windows installer (NSIS 3)
;
; Build it with installer/build-installer.sh, which passes the defines below.
; Manual build:
;   makensis -INPUTCHARSET UTF8 -DVERSION=0.022 -DEXE_PATH=... -DFFMPEG_DIR=...
;            -DVCREDIST_PATH=... -DVCREDIST_MIN_MINOR=52 -DOUT_FILE=... installer\Doom3BFGVR.nsi
;
; What it does:
;  - finds DOOM 3 BFG Edition (every Steam library from libraryfolders.vdf, then GOG),
;    and refuses a folder that does not contain the game;
;  - installs the mod exe, its DLLs and the "Fully Possessed" folder next to the game,
;    without touching any original game file; removes files left by older mod versions;
;  - installs the Visual C++ runtime only if the installed one is too old;
;  - asks a few comfort questions and writes them at the end of the VR default configs;
;  - registers an uninstaller (Add/Remove Programs) and creates shortcuts.

Unicode true
ManifestDPIAware true
!ifdef PROBE ; diagnostic build: reports detection results then quits, installs nothing
  RequestExecutionLevel user
!else
  RequestExecutionLevel admin
!endif
SetCompressor /SOLID lzma
SetCompressorDictSize 64

!ifndef VERSION
  !define VERSION "dev"
!endif
!ifndef ROOT
  !define ROOT ".."
!endif
!ifndef EXE_PATH
  !define EXE_PATH "${ROOT}\build-ninja\Doom3BFGVR.exe"
!endif
!ifndef OPENVR_DLL
  !define OPENVR_DLL "${ROOT}\build-ninja\openvr_api.dll"
!endif
!ifndef FFMPEG_DIR
  !define FFMPEG_DIR "${ROOT}\installer\cache\ffmpeg"
!endif
!ifndef VCREDIST_PATH
  !define VCREDIST_PATH "${ROOT}\installer\cache\vc_redist.x64.exe"
!endif
!ifndef VCREDIST_MIN_MINOR
  !define VCREDIST_MIN_MINOR 52 ; MSVC toolset 14.52 (VS 2026) needs runtime >= 14.52
!endif
; Identity of the teleport navigation set (maps\*.aas_player), computed by the
; build script: git tree id of the folder, file count and total size in KB.
!ifndef AAS_ID
  !define AAS_ID "unknown"
!endif
!ifndef AAS_FILES
  !define AAS_FILES 0
!endif
!ifndef AAS_KB
  !define AAS_KB 0
!endif
!ifndef OUT_FILE
  !define OUT_FILE "${ROOT}\installer\out\Doom3BFGVR_Fully_Possessed_${VERSION}_Setup.exe"
!endif

!define PRODUCT_NAME "DOOM 3 BFG VR Fully Possessed"
!define PRODUCT_PUBLISHER "Fully Possessed contributors"
!define PRODUCT_WEB_SITE "https://github.com/NPi2Loup/DOOM-3-BFG-VR"
!define PRODUCT_UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${PRODUCT_NAME}"
!define MOD_DIR "Fully Possessed"
!define GOG_GAME_ID "1135892318"

!include "MUI2.nsh"
!include "nsDialogs.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "WordFunc.nsh"
!include "x64.nsh"
!include "Sections.nsh"
!include "TextFunc.nsh"

Name "${PRODUCT_NAME}"
OutFile "${OUT_FILE}"
; No InstallDir: $INSTDIR stays empty unless /D= is given, so .onInit can tell
; whether to search for the game (a /D= folder must never be overridden).
ShowInstDetails show
ShowUnInstDetails show
BrandingText "${PRODUCT_NAME} ${VERSION}"

VIProductVersion "0.0.0.0"
VIAddVersionKey /LANG=1033 "ProductName" "${PRODUCT_NAME}"
VIAddVersionKey /LANG=1033 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "FileDescription" "${PRODUCT_NAME} installer"
VIAddVersionKey /LANG=1033 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "CompanyName" "${PRODUCT_PUBLISHER}"
VIAddVersionKey /LANG=1033 "LegalCopyright" "GPL v3 - see COPYING.txt"

Var SavedGamesDir   ; <Saved Games>\id Software\DOOM 3 BFG\Fully Possessed
Var HasUserConfig   ; 1 if the player already has saved VR settings
Var Dlg
Var CtlTurn
Var CtlVignette
Var CtlBody
Var CtlReset
Var PrefTurn        ; 0 = snap 45, 1 = snap 30, 2 = smooth
Var PrefVignette    ; 0 = none, 1 = reduced FOV while moving
Var PrefBody        ; 0 = full body, 1 = hands only
Var PrefReset       ; 1 = back up existing VR settings so the choices apply
Var AasState        ; teleport navigation in $INSTDIR: 0 = absent, 1 = up to date, 2 = outdated
Var AasCheckedDir   ; $INSTDIR the state above was computed for
Var AasDesc         ; description of the teleport component, starting with its status

; ---------------------------------------------------------------------------
; Pages

!define MUI_ABORTWARNING
!define MUI_LANGDLL_REGISTRY_ROOT HKLM
!define MUI_LANGDLL_REGISTRY_KEY "${PRODUCT_UNINST_KEY}"
!define MUI_LANGDLL_REGISTRY_VALUENAME "NSIS:Language"
!define MUI_ICON "${ROOT}\neo\sys\win32\rc\res\doom.ico"
!define MUI_UNICON "${NSISDIR}\Contrib\Graphics\Icons\modern-uninstall.ico"

!define MUI_WELCOMEPAGE_TEXT "$(TxtWelcome)"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "${ROOT}\COPYING.txt"
!define MUI_DIRECTORYPAGE_TEXT_TOP "$(TxtDirTop)"
!insertmacro MUI_PAGE_DIRECTORY
!define MUI_PAGE_CUSTOMFUNCTION_PRE ComponentsPre
!insertmacro MUI_PAGE_COMPONENTS
Page custom ComfortPageCreate ComfortPageLeave
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_FUNCTION LaunchGame
!define MUI_FINISHPAGE_RUN_NOTCHECKED
!define MUI_FINISHPAGE_SHOWREADME "$INSTDIR\README.txt"
!define MUI_FINISHPAGE_SHOWREADME_NOTCHECKED
!define MUI_FINISHPAGE_TEXT "$(TxtFinish)"
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "French"
!insertmacro MUI_RESERVEFILE_LANGDLL

; ---------------------------------------------------------------------------
; Strings

LangString TxtWelcome ${LANG_ENGLISH} "This will install the VR mod ${PRODUCT_NAME} ${VERSION} into your DOOM 3 BFG Edition folder (Steam or GOG).$\r$\n$\r$\nThe original game is not modified: it stays playable with Doom3BFG.exe.$\r$\n$\r$\nRequirements: DOOM 3 BFG Edition, a PC VR headset and SteamVR (Quest users: Virtual Desktop or Steam Link)."
LangString TxtWelcome ${LANG_FRENCH} "Cet assistant va installer le mod VR ${PRODUCT_NAME} ${VERSION} dans votre dossier DOOM 3 BFG Edition (Steam ou GOG).$\r$\n$\r$\nLe jeu d'origine n'est pas modifié : il reste jouable avec Doom3BFG.exe.$\r$\n$\r$\nPrérequis : DOOM 3 BFG Edition, un casque VR PC et SteamVR (Quest : Virtual Desktop ou Steam Link)."
LangString TxtDirTop ${LANG_ENGLISH} "Select the DOOM 3 BFG Edition folder (the one containing Doom3BFG.exe). It was searched in your Steam libraries and GOG installs; Next stays disabled until the game is found in the chosen folder."
LangString TxtDirTop ${LANG_FRENCH} "Choisissez le dossier de DOOM 3 BFG Edition (celui qui contient Doom3BFG.exe). Il a été recherché dans vos bibliothèques Steam et dans GOG ; le bouton Suivant reste grisé tant que le jeu n'est pas trouvé dans le dossier choisi."
LangString TxtFinish ${LANG_ENGLISH} "Start SteamVR (or Virtual Desktop), then launch ${PRODUCT_NAME} from the desktop or Start menu shortcut.$\r$\n$\r$\nAll comfort options can be changed later in the game menu: Settings > VR."
LangString TxtFinish ${LANG_FRENCH} "Lancez SteamVR (ou Virtual Desktop), puis ${PRODUCT_NAME} depuis le raccourci du Bureau ou du menu Démarrer.$\r$\n$\r$\nToutes les options de confort restent modifiables dans le menu du jeu : Settings > VR."

LangString TxtComfortTitle ${LANG_ENGLISH} "VR comfort"
LangString TxtComfortTitle ${LANG_FRENCH} "Confort VR"
LangString TxtComfortSub ${LANG_ENGLISH} "Choose how you want to play. Everything can be changed later in the game menu."
LangString TxtComfortSub ${LANG_FRENCH} "Choisissez votre façon de jouer. Tout reste modifiable ensuite dans le menu du jeu."
LangString TxtTurn ${LANG_ENGLISH} "Turning with the right stick:"
LangString TxtTurn ${LANG_FRENCH} "Rotation au joystick droit :"
LangString TxtTurnSnap45 ${LANG_ENGLISH} "Snap turn 45° (most comfortable)"
LangString TxtTurnSnap45 ${LANG_FRENCH} "Par crans de 45° (le plus confortable)"
LangString TxtTurnSnap30 ${LANG_ENGLISH} "Snap turn 30°"
LangString TxtTurnSnap30 ${LANG_FRENCH} "Par crans de 30°"
LangString TxtTurnSmooth ${LANG_ENGLISH} "Smooth turn (for VR veterans)"
LangString TxtTurnSmooth ${LANG_FRENCH} "Fluide (pour les habitués de la VR)"
LangString TxtVignette ${LANG_ENGLISH} "Anti motion sickness while moving with the stick:"
LangString TxtVignette ${LANG_FRENCH} "Anti-nausée pendant les déplacements au joystick :"
LangString TxtVignetteOff ${LANG_ENGLISH} "None"
LangString TxtVignetteOff ${LANG_FRENCH} "Aucun"
LangString TxtVignetteOn ${LANG_ENGLISH} "Reduce field of view (vignette)"
LangString TxtVignetteOn ${LANG_FRENCH} "Réduire le champ de vision (vignette)"
LangString TxtBody ${LANG_ENGLISH} "Player body:"
LangString TxtBody ${LANG_FRENCH} "Corps du joueur :"
LangString TxtBodyFull ${LANG_ENGLISH} "Full body"
LangString TxtBodyFull ${LANG_FRENCH} "Corps complet"
LangString TxtBodyHands ${LANG_ENGLISH} "Hands only"
LangString TxtBodyHands ${LANG_FRENCH} "Mains seulement"
LangString TxtTeleport ${LANG_ENGLISH} "Teleport is always available (right hand). Left-handed players: switch the weapon hand in the game menu."
LangString TxtTeleport ${LANG_FRENCH} "La téléportation reste toujours disponible (main droite). Gauchers : changez la main de l'arme dans le menu du jeu."
LangString TxtReset ${LANG_ENGLISH} "Apply these choices to my existing VR settings (they will be backed up first)"
LangString TxtReset ${LANG_FRENCH} "Appliquer ces choix à mes réglages VR existants (ils seront d'abord sauvegardés)"
LangString TxtResetNote ${LANG_ENGLISH} "Saved VR settings were found: unless you tick the box, they are kept and these choices only apply to a fresh profile."
LangString TxtResetNote ${LANG_FRENCH} "Des réglages VR enregistrés ont été trouvés : sans cocher la case, ils sont conservés et ces choix ne s'appliquent qu'à un nouveau profil."

LangString TxtNoGame ${LANG_ENGLISH} "DOOM 3 BFG Edition was not found automatically. Please select its folder on the next page."
LangString TxtNoGame ${LANG_FRENCH} "DOOM 3 BFG Edition n'a pas été trouvé automatiquement. Indiquez son dossier à la page suivante."
LangString TxtVcRedist ${LANG_ENGLISH} "Installing the Microsoft Visual C++ runtime..."
LangString TxtVcRedist ${LANG_FRENCH} "Installation du runtime Microsoft Visual C++..."
LangString TxtVcRedistFail ${LANG_ENGLISH} "The Microsoft Visual C++ runtime could not be installed (code $0). If the game does not start, install it from https://aka.ms/vc14/vc_redist.x64.exe"
LangString TxtVcRedistFail ${LANG_FRENCH} "Le runtime Microsoft Visual C++ n'a pas pu être installé (code $0). Si le jeu ne démarre pas, installez-le depuis https://aka.ms/vc14/vc_redist.x64.exe"

LangString SecCoreName ${LANG_ENGLISH} "Fully Possessed"
LangString SecCoreName ${LANG_FRENCH} "Fully Possessed"
LangString SecShortcutName ${LANG_ENGLISH} "Desktop shortcut"
LangString SecShortcutName ${LANG_FRENCH} "Raccourci sur le Bureau"
LangString TxtAasNew ${LANG_ENGLISH} "Teleport data (1.2 GB)"
LangString TxtAasNew ${LANG_FRENCH} "Téléportation (1,2 Go)"
LangString TxtAasUpdate ${LANG_ENGLISH} "Teleport data (1.2 GB)"
LangString TxtAasUpdate ${LANG_FRENCH} "Téléportation (1,2 Go)"
LangString TxtAasUpToDate ${LANG_ENGLISH} "Teleport (up to date)"
LangString TxtAasUpToDate ${LANG_FRENCH} "Téléportation (à jour)"

; Status line put first in the teleport component description
LangString TxtAasStatusNew ${LANG_ENGLISH} "Not installed yet: recommended."
LangString TxtAasStatusNew ${LANG_FRENCH} "Pas encore installée : recommandée."
LangString TxtAasStatusUpdate ${LANG_ENGLISH} "Installed but outdated: update recommended."
LangString TxtAasStatusUpdate ${LANG_FRENCH} "Installée mais pas à jour : mise à jour recommandée."
LangString TxtAasStatusUpToDate ${LANG_ENGLISH} "Already installed and up to date: no need to reinstall it."
LangString TxtAasStatusUpToDate ${LANG_FRENCH} "Déjà installée et à jour : inutile de la réinstaller."

LangString DescCore ${LANG_ENGLISH} "The mod itself: executable, libraries and the Fully Possessed data folder."
LangString DescCore ${LANG_FRENCH} "Le mod lui-même : exécutable, bibliothèques et dossier de données Fully Possessed."
LangString DescAas ${LANG_ENGLISH} "Teleport navigation data (1.2 GB). Without it you can only teleport where a zombie could walk."
LangString DescAas ${LANG_FRENCH} "Données de téléportation (1,2 Go). Sans elles, on ne se téléporte que là où un zombie peut marcher."
LangString DescShortcut ${LANG_ENGLISH} "Shortcut on the desktop."
LangString DescShortcut ${LANG_FRENCH} "Raccourci sur le Bureau."

; ---------------------------------------------------------------------------
; Helpers

; Puts "$R9" into $INSTDIR if it holds the game. Leaves $INSTDIR alone otherwise.
!macro TryGameDir DIR
  StrCpy $R9 "${DIR}"
  ${If} $R9 != ""
  ${AndIf} ${FileExists} "$R9\Doom3BFG.exe"
    StrCpy $INSTDIR $R9
    Goto found_game
  ${EndIf}
!macroend

; Returns (on the stack) the text between the first pair of double quotes found
; after the "path" key of a libraryfolders.vdf line; empty if none.
Function VdfPathValue
  Exch $0 ; line
  Push $1
  Push $2
  Push $3
  StrCpy $3 ""
  ${WordFind} $0 '"path"' "E+1}" $1
  IfErrors done
  ; $1 = rest of the line after "path", e.g.  <tabs>"F:\\SteamLibrary"<crlf>
  StrCpy $2 0
  skip:
    StrCpy $0 $1 1 $2
    StrCmp $0 "" done
    StrCmp $0 '"' copy
    IntOp $2 $2 + 1
    Goto skip
  copy:
    IntOp $2 $2 + 1
    StrCpy $0 $1 1 $2
    StrCmp $0 "" done
    StrCmp $0 '"' unescape
    StrCpy $3 "$3$0"
    Goto copy
  unescape:
    ${WordReplace} $3 "\\" "\" "+" $3
  done:
  ClearErrors
  Pop $2
  Pop $1
  Exch $3
FunctionEnd

Function FindGame
  ; 1. GOG
  SetRegView 32
  ReadRegStr $0 HKLM "Software\GOG.com\Games\${GOG_GAME_ID}" "path"
  !insertmacro TryGameDir "$0"
  ReadRegStr $0 HKCU "Software\GOG.com\Games\${GOG_GAME_ID}" "path"
  !insertmacro TryGameDir "$0"

  ; 2. Steam: main library, then every library listed in libraryfolders.vdf
  ReadRegStr $0 HKCU "Software\Valve\Steam" "SteamPath"
  ${If} $0 == ""
    ReadRegStr $0 HKLM "Software\Valve\Steam" "InstallPath"
  ${EndIf}
  ${If} $0 != ""
    ${WordReplace} $0 "/" "\" "+" $0
    !insertmacro TryGameDir "$0\steamapps\common\DOOM 3 BFG Edition"
    ClearErrors
    FileOpen $1 "$0\steamapps\libraryfolders.vdf" r
    ${IfNot} ${Errors}
      ${Do}
        ClearErrors
        FileRead $1 $2
        ${If} ${Errors}
          ${Break}
        ${EndIf}
        Push $2
        Call VdfPathValue
        Pop $3
        ${If} $3 != ""
        ${AndIf} ${FileExists} "$3\steamapps\common\DOOM 3 BFG Edition\Doom3BFG.exe"
          FileClose $1
          StrCpy $INSTDIR "$3\steamapps\common\DOOM 3 BFG Edition"
          Goto found_game
        ${EndIf}
      ${Loop}
      FileClose $1
    ${EndIf}
  ${EndIf}

  ; 3. A previous install of this mod
  ReadRegStr $0 HKLM "${PRODUCT_UNINST_KEY}" "InstallLocation"
  !insertmacro TryGameDir "$0"

  MessageBox MB_ICONINFORMATION|MB_OK "$(TxtNoGame)" /SD IDOK
  Return

  found_game:
FunctionEnd

; Resolves the Saved Games known folder (it can be moved by the user).
Function FindSavedGames
  System::Call 'shell32::SHGetKnownFolderPath(g "{4C5C32FF-BB9D-43b0-B5B4-2D72E54EAAA4}", i 0, p 0, *p .r1) i .r0'
  ${If} $0 = 0
    System::Call '*$1(&w${NSIS_MAX_STRLEN} .r2)'
    System::Call 'ole32::CoTaskMemFree(p r1)'
  ${Else}
    StrCpy $2 "$PROFILE\Saved Games"
  ${EndIf}
  StrCpy $SavedGamesDir "$2\id Software\DOOM 3 BFG\${MOD_DIR}"
  StrCpy $HasUserConfig 0
  ${If} ${FileExists} "$SavedGamesDir\vr_openvr.cfg"
  ${OrIf} ${FileExists} "$SavedGamesDir\vr_oculus.cfg"
    StrCpy $HasUserConfig 1
  ${EndIf}
FunctionEnd

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP|MB_OK "64-bit Windows is required." /SD IDOK
    Abort
  ${EndIf}
  !insertmacro MUI_LANGDLL_DISPLAY
  StrCpy $PrefTurn 0
  StrCpy $PrefVignette 0
  StrCpy $PrefBody 0
  StrCpy $PrefReset 0
  ${If} $INSTDIR == ""
    Call FindGame
  ${EndIf}
  ${If} $INSTDIR == ""
    StrCpy $INSTDIR "$PROGRAMFILES32\Steam\steamapps\common\DOOM 3 BFG Edition"
  ${EndIf}
  Call FindSavedGames
  StrCpy $AasCheckedDir "?"
  Call UpdateAasSection
!ifdef PROBE
  Push "onInit"
  Call ProbeReport
!endif
FunctionEnd

; Next is disabled until the chosen folder contains the game.
Function .onVerifyInstDir
  ${IfNot} ${FileExists} "$INSTDIR\Doom3BFG.exe"
    Abort
  ${EndIf}
FunctionEnd

; ---------------------------------------------------------------------------
; Comfort page

Function ComfortPageCreate
!ifdef PROBE
  Push "comfort (probe stops here, nothing installed)"
  Call ProbeReport
  Quit
!endif
  !insertmacro MUI_HEADER_TEXT "$(TxtComfortTitle)" "$(TxtComfortSub)"
  nsDialogs::Create 1018
  Pop $Dlg
  ${If} $Dlg == error
    Abort
  ${EndIf}

  ${NSD_CreateLabel} 0 0 100% 10u "$(TxtTurn)"
  Pop $0
  ${NSD_CreateDropList} 0 11u 70% 60u ""
  Pop $CtlTurn
  ${NSD_CB_AddString} $CtlTurn "$(TxtTurnSnap45)"
  ${NSD_CB_AddString} $CtlTurn "$(TxtTurnSnap30)"
  ${NSD_CB_AddString} $CtlTurn "$(TxtTurnSmooth)"
  SendMessage $CtlTurn ${CB_SETCURSEL} $PrefTurn 0

  ${NSD_CreateLabel} 0 30u 100% 10u "$(TxtVignette)"
  Pop $0
  ${NSD_CreateDropList} 0 41u 70% 60u ""
  Pop $CtlVignette
  ${NSD_CB_AddString} $CtlVignette "$(TxtVignetteOff)"
  ${NSD_CB_AddString} $CtlVignette "$(TxtVignetteOn)"
  SendMessage $CtlVignette ${CB_SETCURSEL} $PrefVignette 0

  ${NSD_CreateLabel} 0 60u 100% 10u "$(TxtBody)"
  Pop $0
  ${NSD_CreateDropList} 0 71u 70% 60u ""
  Pop $CtlBody
  ${NSD_CB_AddString} $CtlBody "$(TxtBodyFull)"
  ${NSD_CB_AddString} $CtlBody "$(TxtBodyHands)"
  SendMessage $CtlBody ${CB_SETCURSEL} $PrefBody 0

  ${NSD_CreateLabel} 0 90u 100% 18u "$(TxtTeleport)"
  Pop $0

  StrCpy $CtlReset ""
  ${If} $HasUserConfig = 1
    ${NSD_CreateLabel} 0 110u 100% 18u "$(TxtResetNote)"
    Pop $0
    ${NSD_CreateCheckbox} 0 129u 100% 10u "$(TxtReset)"
    Pop $CtlReset
    ${If} $PrefReset = 1
      ${NSD_Check} $CtlReset
    ${EndIf}
  ${EndIf}

  nsDialogs::Show
FunctionEnd

Function ComfortPageLeave
  SendMessage $CtlTurn ${CB_GETCURSEL} 0 0 $PrefTurn
  SendMessage $CtlVignette ${CB_GETCURSEL} 0 0 $PrefVignette
  SendMessage $CtlBody ${CB_GETCURSEL} 0 0 $PrefBody
  ${If} $CtlReset != ""
    ${NSD_GetState} $CtlReset $PrefReset
  ${EndIf}
FunctionEnd

; Appends the comfort choices to one VR default config ($0 = file name).
; These files are exec'd at startup before the player's own vr_*.cfg, so the
; choices act as defaults and never override what the player sets in game.
; Starts the game from the finish page without admin rights (the installer is
; elevated; SteamVR does not like elevated apps). Explorer starts it as the user.
Function LaunchGame
  SetOutPath "$INSTDIR"
  Exec '"$WINDIR\explorer.exe" "$INSTDIR\Doom3BFGVR.exe"'
FunctionEnd

Function WriteComfortPrefs
  ClearErrors
  FileOpen $1 "$INSTDIR\${MOD_DIR}\$0" a
  IfErrors done
  FileSeek $1 0 END
  FileWrite $1 "$\r$\n// Comfort choices made in the installer (${VERSION})$\r$\n"
  ${If} $PrefTurn = 2
    ; smooth turn: same as choosing "Analog" in Settings > VR > Safety Protocols
    FileWrite $1 'set vr_comfortDelta "10"$\r$\n'
    FileWrite $1 'bind "STEAMVR_RIGHT_PAD_LEFT" "_left"$\r$\n'
    FileWrite $1 'bind "STEAMVR_RIGHT_PAD_RIGHT" "_right"$\r$\n'
    FileWrite $1 'bind "TOUCH_RIGHT_STICK_LEFT" "_left"$\r$\n'
    FileWrite $1 'bind "TOUCH_RIGHT_STICK_RIGHT" "_right"$\r$\n'
  ${ElseIf} $PrefTurn = 1
    FileWrite $1 'set vr_comfortDelta "30"$\r$\n'
  ${Else}
    FileWrite $1 'set vr_comfortDelta "45"$\r$\n'
  ${EndIf}
  ${If} $PrefVignette = 1
    FileWrite $1 'set vr_motionSickness "2"$\r$\n'
  ${Else}
    FileWrite $1 'set vr_motionSickness "0"$\r$\n'
  ${EndIf}
  ${If} $PrefBody = 1
    FileWrite $1 'set vr_playerBodyMode "1"$\r$\n'
  ${Else}
    FileWrite $1 'set vr_playerBodyMode "0"$\r$\n'
  ${EndIf}
  FileClose $1
  done:
FunctionEnd

; ---------------------------------------------------------------------------
; Sections

Section "!$(SecCoreName)" SecCore
  SectionIn RO
  SetShellVarContext all
  SetOutPath "$INSTDIR"
  SetOverwrite on

  ; Files of older mod versions (all of them live in the game folder or in base\).
  !include "legacy_cleanup.nsh"
  Delete "$INSTDIR\${MOD_DIR}\vr_default.cfg"

  ; Replace the mod data folder instead of merging, so files removed from the
  ; mod do not linger. Keep maps\ (teleport navigation, handled below) and
  ; generated\ (engine cache).
  RMDir /r "$INSTDIR\${MOD_DIR}\def"
  RMDir /r "$INSTDIR\${MOD_DIR}\dict"
  RMDir /r "$INSTDIR\${MOD_DIR}\guis"
  RMDir /r "$INSTDIR\${MOD_DIR}\materials"
  RMDir /r "$INSTDIR\${MOD_DIR}\models"
  RMDir /r "$INSTDIR\${MOD_DIR}\particles"
  RMDir /r "$INSTDIR\${MOD_DIR}\script"
  RMDir /r "$INSTDIR\${MOD_DIR}\skins"

  File "${EXE_PATH}"
  File "${OPENVR_DLL}"
  File "${FFMPEG_DIR}\avcodec-58.dll"
  File "${FFMPEG_DIR}\avformat-58.dll"
  File "${FFMPEG_DIR}\avutil-56.dll"
  File "${FFMPEG_DIR}\swresample-3.dll"
  File "${FFMPEG_DIR}\swscale-5.dll"
  File "${ROOT}\README.txt"
  File "${ROOT}\COPYING.txt"
  File /r /x maps /x generated "${ROOT}\vr_assets\${MOD_DIR}"

  ; Visual C++ runtime, only if the installed one is older than the build toolset.
  SetRegView 64
  ReadRegDWORD $0 HKLM "SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64" "Installed"
  ReadRegDWORD $1 HKLM "SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64" "Minor"
  SetRegView 32
  ${If} $0 <> 1
  ${OrIf} $1 < ${VCREDIST_MIN_MINOR}
    DetailPrint "$(TxtVcRedist)"
    InitPluginsDir
    SetOutPath "$PLUGINSDIR"
    File "/oname=vc_redist.x64.exe" "${VCREDIST_PATH}"
    ExecWait '"$PLUGINSDIR\vc_redist.x64.exe" /install /quiet /norestart' $0
    ; 0 = ok, 1638 = newer already installed, 3010 = ok but reboot needed
    ${If} $0 <> 0
    ${AndIf} $0 <> 1638
    ${AndIf} $0 <> 3010
      MessageBox MB_ICONEXCLAMATION|MB_OK "$(TxtVcRedistFail)" /SD IDOK
    ${EndIf}
    SetOutPath "$INSTDIR"
  ${EndIf}
SectionEnd

; Name set at run time by UpdateAasSection (new / update / up to date).
Section "Teleport navigation" SecAas
  SetOutPath "$INSTDIR\${MOD_DIR}"
  SetOverwrite on
!ifndef SKIP_AAS_PAYLOAD ; fast test builds (build-installer.sh with FAST=1)
  File /r "${ROOT}\vr_assets\${MOD_DIR}\maps"
  StrCpy $AasState 1
!endif
  SetOutPath "$INSTDIR"
SectionEnd

Section "$(SecShortcutName)" SecShortcut
  SetShellVarContext current
  SetOutPath "$INSTDIR" ; working directory of the shortcut
  CreateShortCut "$DESKTOP\${PRODUCT_NAME}.lnk" "$INSTDIR\Doom3BFGVR.exe"
SectionEnd

Section -Post
  ${IfNot} ${SectionIsSelected} ${SecAas}
    StrCpy $AasCheckedDir "?"
    Call CheckAas
  ${EndIf}
  DetailPrint "Teleport navigation state: $AasState (0 absent, 1 up to date, 2 outdated)"
  ${If} $AasState = 1
    FileOpen $0 "$INSTDIR\${MOD_DIR}\teleport-nav.id" w
    FileWrite $0 "${AAS_ID}"
    FileClose $0
  ${EndIf}
  ; Comfort choices (files were freshly copied above, so this never stacks up).
  StrCpy $0 "vr_openvr_default.cfg"
  Call WriteComfortPrefs
  StrCpy $0 "vr_oculus_default.cfg"
  Call WriteComfortPrefs
  ${If} $PrefReset = 1
    ${GetTime} "" "L" $2 $3 $4 $5 $6 $7 $8
    ${If} ${FileExists} "$SavedGamesDir\vr_openvr.cfg"
      Rename "$SavedGamesDir\vr_openvr.cfg" "$SavedGamesDir\vr_openvr.cfg.$4$3$2-$6$7$8.bak"
    ${EndIf}
    ${If} ${FileExists} "$SavedGamesDir\vr_oculus.cfg"
      Rename "$SavedGamesDir\vr_oculus.cfg" "$SavedGamesDir\vr_oculus.cfg.$4$3$2-$6$7$8.bak"
    ${EndIf}
  ${EndIf}

  SetShellVarContext all
  SetOutPath "$INSTDIR"
  CreateDirectory "$SMPROGRAMS\${PRODUCT_NAME}"
  CreateShortCut "$SMPROGRAMS\${PRODUCT_NAME}\${PRODUCT_NAME}.lnk" "$INSTDIR\Doom3BFGVR.exe"
  CreateShortCut "$SMPROGRAMS\${PRODUCT_NAME}\README.lnk" "$INSTDIR\README.txt"
  CreateShortCut "$SMPROGRAMS\${PRODUCT_NAME}\Uninstall.lnk" "$INSTDIR\uninst-fullypossessed.exe"

  WriteUninstaller "$INSTDIR\uninst-fullypossessed.exe"
  WriteRegStr HKLM "${PRODUCT_UNINST_KEY}" "DisplayName" "${PRODUCT_NAME}"
  WriteRegStr HKLM "${PRODUCT_UNINST_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${PRODUCT_UNINST_KEY}" "Publisher" "${PRODUCT_PUBLISHER}"
  WriteRegStr HKLM "${PRODUCT_UNINST_KEY}" "URLInfoAbout" "${PRODUCT_WEB_SITE}"
  WriteRegStr HKLM "${PRODUCT_UNINST_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${PRODUCT_UNINST_KEY}" "DisplayIcon" "$INSTDIR\Doom3BFGVR.exe"
  WriteRegStr HKLM "${PRODUCT_UNINST_KEY}" "UninstallString" '"$INSTDIR\uninst-fullypossessed.exe"'
  WriteRegDWORD HKLM "${PRODUCT_UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKLM "${PRODUCT_UNINST_KEY}" "NoRepair" 1
  ${GetSize} "$INSTDIR\${MOD_DIR}" "/S=0K" $0 $1 $2
  IntFmt $0 "0x%08X" $0
  WriteRegDWORD HKLM "${PRODUCT_UNINST_KEY}" "EstimatedSize" "$0"
  ; the uninstaller of very old versions is obsolete now
  Delete "$INSTDIR\uninst.exe"
SectionEnd

; Sets $AasState for the current $INSTDIR. Installs made by this installer have a
; teleport-nav.id marker; older installs (zip) are recognised by file count and size.
Function CheckAas
  StrCpy $AasState 0
  StrCpy $AasCheckedDir $INSTDIR
  ${If} ${FileExists} "$INSTDIR\${MOD_DIR}\teleport-nav.id"
    FileOpen $0 "$INSTDIR\${MOD_DIR}\teleport-nav.id" r
    FileRead $0 $1
    FileClose $0
    ${TrimNewLines} $1 $1
    ${If} $1 == "${AAS_ID}"
      StrCpy $AasState 1
    ${Else}
      StrCpy $AasState 2
    ${EndIf}
  ${ElseIf} ${FileExists} "$INSTDIR\${MOD_DIR}\maps\*.*"
    ${GetSize} "$INSTDIR\${MOD_DIR}\maps" "/S=0K" $1 $2 $3
    StrCpy $AasState 2
    ${If} $2 = ${AAS_FILES}
      IntOp $4 $1 - ${AAS_KB}
      ; GetSize may round per file: allow 64 KB of slack
      ${If} $4 >= -64
      ${AndIf} $4 <= 64
        StrCpy $AasState 1
      ${EndIf}
    ${ElseIf} $2 = 0
      StrCpy $AasState 0
    ${EndIf}
  ${EndIf}
FunctionEnd

; Names and preselects the teleport navigation component from $AasState.
; The state and selection are recomputed only when the game folder changed, so a
; manual choice is kept. The name is always rewritten: NSIS resets section names
; when it applies the language, after .onInit.
Function UpdateAasSection
  ${If} $AasCheckedDir != $INSTDIR
    Call CheckAas
    ${If} $AasState = 1
      !insertmacro UnselectSection ${SecAas}
    ${Else}
      !insertmacro SelectSection ${SecAas}
    ${EndIf}
  ${EndIf}
  ${If} $AasState = 1
    SectionSetText ${SecAas} "$(TxtAasUpToDate)"
  ${ElseIf} $AasState = 2
    SectionSetText ${SecAas} "$(TxtAasUpdate)"
  ${Else}
    SectionSetText ${SecAas} "$(TxtAasNew)"
  ${EndIf}
FunctionEnd

!ifdef PROBE
Function ProbeReport
  Exch $2
  SectionGetFlags ${SecAas} $1
  FileOpen $0 "$EXEDIR\probe.txt" a
  FileSeek $0 0 END
  FileWrite $0 "[$2] INSTDIR=$INSTDIR$\r$\nAasState=$AasState$\r$\nAasCheckedDir=$AasCheckedDir$\r$\nSecAasFlags=$1$\r$\nSavedGames=$SavedGamesDir HasUserConfig=$HasUserConfig$\r$\n"
  FileClose $0
  Pop $2
FunctionEnd
!endif

Function ComponentsPre
  Call UpdateAasSection
  ${If} $AasState = 1
    StrCpy $AasDesc "$(TxtAasStatusUpToDate)$\r$\n$\r$\n$(DescAas)"
  ${ElseIf} $AasState = 2
    StrCpy $AasDesc "$(TxtAasStatusUpdate)$\r$\n$\r$\n$(DescAas)"
  ${Else}
    StrCpy $AasDesc "$(TxtAasStatusNew)$\r$\n$\r$\n$(DescAas)"
  ${EndIf}
!ifdef PROBE
  Push "components"
  Call ProbeReport
!endif
FunctionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecCore} "$(DescCore)"
  !insertmacro MUI_DESCRIPTION_TEXT ${SecAas} "$AasDesc"
  !insertmacro MUI_DESCRIPTION_TEXT ${SecShortcut} "$(DescShortcut)"
!insertmacro MUI_FUNCTION_DESCRIPTION_END

; ---------------------------------------------------------------------------
; Uninstaller: removes only what this installer put there. Saved games and the
; player's settings (in Saved Games) are kept.

Function un.onInit
  !insertmacro MUI_UNGETLANGUAGE
FunctionEnd

Section Uninstall
  Delete "$INSTDIR\Doom3BFGVR.exe"
  Delete "$INSTDIR\avcodec-58.dll"
  Delete "$INSTDIR\avformat-58.dll"
  Delete "$INSTDIR\avutil-56.dll"
  Delete "$INSTDIR\swresample-3.dll"
  Delete "$INSTDIR\swscale-5.dll"
  Delete "$INSTDIR\openvr_api.dll"
  Delete "$INSTDIR\README.txt"
  ; COPYING.txt (GPL text) is kept: other DOOM 3 BFG mods ship the same file.
  RMDir /r "$INSTDIR\${MOD_DIR}"

  SetShellVarContext current
  Delete "$DESKTOP\${PRODUCT_NAME}.lnk"
  SetShellVarContext all
  Delete "$DESKTOP\${PRODUCT_NAME}.lnk"
  RMDir /r "$SMPROGRAMS\${PRODUCT_NAME}"

  Delete "$INSTDIR\uninst-fullypossessed.exe"
  DeleteRegKey HKLM "${PRODUCT_UNINST_KEY}"
  SetAutoClose true
SectionEnd
