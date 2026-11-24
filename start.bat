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
echo  ===================================================
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%PROJECT_DIR%tools\install_godot.ps1" -Version %GODOT_VER% -Dest "%GODOT_DIR%"
if errorlevel 1 goto :no_godot
if exist "%GODOT_DIR%\Godot_v%GODOT_VER%-stable_win64.exe" set "GODOT=%GODOT_DIR%\Godot_v%GODOT_VER%-stable_win64.exe"
if not defined GODOT goto :no_godot

:have_godot
rem Beim ersten Start (oder nach einem frischen Download) Projekt einmal einrichten
if exist "%PROJECT_DIR%.godot\global_script_class_cache.cfg" goto :launch
echo.
echo  Erster Start: Das Spiel wird eingerichtet - das dauert etwa eine Minute ...
"%GODOT%" --headless --path "%PROJECT_ARG%" --import >nul 2>nul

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
echo  Bitte pruefe die Internetverbindung und starte start.bat erneut,
echo  oder lade Godot %GODOT_VER% (Windows, 64 Bit) selbst von
echo  https://godotengine.org/download und lege die Datei
echo  Godot_v%GODOT_VER%-stable_win64.exe in den Ordner "godot" neben start.bat.
echo.
pause
exit /b 1
