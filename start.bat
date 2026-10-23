@echo off
setlocal EnableExtensions
title Delivery Chaos

rem ============================================================
rem  Delivery Chaos starten - einfach doppelklicken.
rem  Sucht Godot 4.7 automatisch (auch im Ordner "Downloads").
rem ============================================================

set "PROJECT_DIR=%~dp0"
rem Pfad ohne abschliessendes Backslash (sonst frisst es das Anfuehrungszeichen)
set "PROJECT_ARG=%PROJECT_DIR:~0,-1%"
set "GODOT="

rem 1) Godot direkt im Projektordner oder im Unterordner godot\
for %%F in ("%PROJECT_DIR%godot\Godot_v4.7*_win64.exe" "%PROJECT_DIR%Godot_v4.7*_win64.exe") do (
    if not defined GODOT if exist "%%~fF" set "GODOT=%%~fF"
)

rem 2) Download-Ordner (die Datei kann auch ein Ordner mit gleichem Namen sein)
for %%F in (
    "%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
    "%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe"
    "%USERPROFILE%\Downloads\Sudo-Bug-main\tools\Godot_v4.7.2-stable_win64.exe"
    "%USERPROFILE%\Desktop\Godot_v4.7.2-stable_win64.exe"
) do (
    if not defined GODOT if exist "%%~fF" if not exist "%%~fF\" set "GODOT=%%~fF"
)

rem 3) Godot im PATH
if not defined GODOT (
    where godot >nul 2>nul && for /f "delims=" %%G in ('where godot') do if not defined GODOT set "GODOT=%%G"
)

if not defined GODOT (
    echo.
    echo  Godot 4.7 wurde nicht gefunden.
    echo  Lege Godot_v4.7.2-stable_win64.exe in den Ordner "godot" neben diese Datei
    echo  ^(oder nach Downloads^) und starte start.bat erneut.
    echo.
    pause
    exit /b 1
)

rem Beim ersten Start (oder nach einem frischen Download) Projekt einmal importieren
if not exist "%PROJECT_DIR%.godot\global_script_class_cache.cfg" (
    echo Erster Start: Projekt wird eingerichtet, das dauert kurz ...
    "%GODOT%" --headless --path "%PROJECT_ARG%" --import >nul 2>nul
)

start "Delivery Chaos" "%GODOT%" --path "%PROJECT_ARG%"
exit /b 0
