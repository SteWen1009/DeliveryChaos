@echo off
setlocal EnableExtensions
title Delivery Chaos

rem ============================================================
rem  Delivery Chaos starten - einfach doppelklicken.
rem  Ist Godot nicht vorhanden, wird es einmalig automatisch
rem  heruntergeladen (offiziell, mit Pruefsumme) - nur Internet noetig.
rem ============================================================

set "GODOT_VER=4.7.2"
set "PROJECT_DIR=%~dp0"
rem Pfad ohne abschliessendes Backslash (sonst frisst es das Anfuehrungszeichen)
set "PROJECT_ARG=%PROJECT_DIR:~0,-1%"
set "GODOT_DIR=%PROJECT_DIR%godot"
set "GODOT="

rem 1) Godot im Ordner "godot" neben dieser Datei (dorthin wird auch automatisch installiert)
for %%F in ("%GODOT_DIR%\Godot_v%GODOT_VER%-stable_win64.exe" "%PROJECT_DIR%Godot_v%GODOT_VER%-stable_win64.exe") do (
    if not defined GODOT if exist "%%~fF" set "GODOT=%%~fF"
)

rem 2) schon vorhandene Godot-Installationen suchen (mit DC_LOCAL_ONLY=1 uebersprungen)
if not defined DC_LOCAL_ONLY (
    for %%F in (
        "%USERPROFILE%\Downloads\Godot_v%GODOT_VER%-stable_win64.exe\Godot_v%GODOT_VER%-stable_win64.exe"
        "%USERPROFILE%\Downloads\Godot_v%GODOT_VER%-stable_win64.exe"
        "%USERPROFILE%\Desktop\Godot_v%GODOT_VER%-stable_win64.exe"
    ) do (
        if not defined GODOT if exist "%%~fF" if not exist "%%~fF\" set "GODOT=%%~fF"
    )
    if not defined GODOT (
        where godot >nul 2>nul && for /f "delims=" %%G in ('where godot') do if not defined GODOT set "GODOT=%%G"
    )
)

rem 3) nichts gefunden: Godot automatisch herunterladen
if not defined GODOT (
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
)
if not defined GODOT goto :no_godot

rem Beim ersten Start (oder nach einem frischen Download) Projekt einmal einrichten
if not exist "%PROJECT_DIR%.godot\global_script_class_cache.cfg" (
    echo.
    echo  Erster Start: Das Spiel wird eingerichtet - das dauert etwa eine Minute ...
    "%GODOT%" --headless --path "%PROJECT_ARG%" --import >nul 2>nul
)

if defined DC_NO_LAUNCH (
    echo  Godot bereit: %GODOT%
    exit /b 0
)
start "Delivery Chaos" "%GODOT%" --path "%PROJECT_ARG%"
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
