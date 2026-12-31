@echo off
setlocal EnableExtensions
title Delivery Chaos

rem ============================================================
rem  Delivery Chaos starten - einfach doppelklicken.
rem  Ist Godot nicht vorhanden, wird es einmalig automatisch
rem  heruntergeladen (offiziell, mit Pruefsumme) - nur Internet noetig.
rem  Hinweis: Diese Datei benutzt bewusst keine Klammer-Bloecke, weil
rem  Ordnernamen mit Klammern (z. B. "(Schule)") sie sonst kaputt machen.
rem ============================================================

set "GODOT_VER=4.7.2"
set "PROJECT_DIR=%~dp0"
rem Pfad ohne abschliessendes Backslash (sonst frisst es das Anfuehrungszeichen)
set "PROJECT_ARG=%PROJECT_DIR:~0,-1%"
set "GODOT_DIR=%PROJECT_DIR%godot"
set "GODOT="

rem 1) Godot im Ordner "godot" neben dieser Datei (dorthin wird auch automatisch installiert)
if exist "%GODOT_DIR%\Godot_v%GODOT_VER%-stable_win64.exe" set "GODOT=%GODOT_DIR%\Godot_v%GODOT_VER%-stable_win64.exe"
if not defined GODOT if exist "%PROJECT_DIR%Godot_v%GODOT_VER%-stable_win64.exe" set "GODOT=%PROJECT_DIR%Godot_v%GODOT_VER%-stable_win64.exe"

rem 2) schon vorhandene Godot-Installationen suchen (mit DC_LOCAL_ONLY=1 uebersprungen)
if defined DC_LOCAL_ONLY goto :after_search
if not defined GODOT if exist "%USERPROFILE%\Downloads\Godot_v%GODOT_VER%-stable_win64.exe\Godot_v%GODOT_VER%-stable_win64.exe" set "GODOT=%USERPROFILE%\Downloads\Godot_v%GODOT_VER%-stable_win64.exe\Godot_v%GODOT_VER%-stable_win64.exe"
if not defined GODOT if exist "%USERPROFILE%\Downloads\Godot_v%GODOT_VER%-stable_win64.exe\" goto :skip_dl_file
if not defined GODOT if exist "%USERPROFILE%\Downloads\Godot_v%GODOT_VER%-stable_win64.exe" set "GODOT=%USERPROFILE%\Downloads\Godot_v%GODOT_VER%-stable_win64.exe"
:skip_dl_file
if not defined GODOT if exist "%USERPROFILE%\Desktop\Godot_v%GODOT_VER%-stable_win64.exe" set "GODOT=%USERPROFILE%\Desktop\Godot_v%GODOT_VER%-stable_win64.exe"
:after_search

if defined GODOT goto :have_godot

rem 3) nichts gefunden: Godot automatisch herunterladen
echo.
echo  ===================================================
echo   Godot %GODOT_VER% wurde nicht gefunden.
echo   Es wird jetzt EINMALIG heruntergeladen und im
echo   Ordner "godot" neben dieser Datei gespeichert.
echo.
echo   Godot %GODOT_VER% was not found. It is now downloaded
echo   ONCE into the "godot" folder next to this file.
echo  ===================================================
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%PROJECT_DIR%tools\install_godot.ps1" -Version %GODOT_VER% -Dest "%GODOT_DIR%"
if errorlevel 1 goto :no_godot
if exist "%GODOT_DIR%\Godot_v%GODOT_VER%-stable_win64.exe" set "GODOT=%GODOT_DIR%\Godot_v%GODOT_VER%-stable_win64.exe"
if not defined GODOT goto :no_godot

:have_godot
rem Beim ersten Start und nach jedem Update (andere Nummer in version.txt) Projekt einmal einrichten:
rem Godot wandelt dabei Modelle und Texturen um. Der Stempel liegt in .godot und kommt nie ins Repo.
set "DC_VER=0"
set "DC_HAVE=-"
if exist "%PROJECT_DIR%version.txt" set /p DC_VER=<"%PROJECT_DIR%version.txt"
if exist "%PROJECT_DIR%.godot\dc_version.txt" set /p DC_HAVE=<"%PROJECT_DIR%.godot\dc_version.txt"
if not exist "%PROJECT_DIR%.godot\global_script_class_cache.cfg" goto :setup
if "%DC_VER%"=="%DC_HAVE%" goto :launch
:setup
echo.
echo  Das Spiel wird eingerichtet - das passiert nur beim ersten Start
echo  und nach einem Update und dauert ein bis drei Minuten ...
echo.
echo  Setting up the game. This happens only on the first start
echo  and after an update and takes one to three minutes ...
"%GODOT%" --headless --path "%PROJECT_ARG%" --import >nul 2>nul
if exist "%PROJECT_DIR%.godot\global_script_class_cache.cfg" copy /y "%PROJECT_DIR%version.txt" "%PROJECT_DIR%.godot\dc_version.txt" >nul

:launch
if defined DC_NO_LAUNCH goto :dry_run
start "Delivery Chaos" "%GODOT%" --path "%PROJECT_ARG%"
exit /b 0

:dry_run
echo  Godot bereit: "%GODOT%"
exit /b 0

:no_godot
echo.
echo  Godot konnte nicht installiert werden.
echo  Bitte pruefe die Internetverbindung und starte DeliveryChaos.bat erneut,
echo  oder lade Godot %GODOT_VER% (Windows, 64 Bit) selbst von
echo  https://godotengine.org/download und lege die Datei
echo  Godot_v%GODOT_VER%-stable_win64.exe in den Ordner "godot" neben DeliveryChaos.bat.
echo.
echo  Godot could not be installed. Please check your internet connection and
echo  start DeliveryChaos.bat again, or download Godot %GODOT_VER% [Windows, 64-bit] from
echo  https://godotengine.org/download and put the file
echo  Godot_v%GODOT_VER%-stable_win64.exe into the "godot" folder next to DeliveryChaos.bat.
echo.
pause
exit /b 1
