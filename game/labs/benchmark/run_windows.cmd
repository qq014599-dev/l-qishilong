@echo off
setlocal
pushd "%~dp0..\..\.."
set "ENGINE=godot"
if defined GODOT_EXE set "ENGINE=%GODOT_EXE%"
"%ENGINE%" --version | findstr /L /B "4.5.1." >nul
if errorlevel 1 (
 echo Set GODOT_EXE to the full path of Godot 4.5.1 console executable.
 popd
 exit /b 1
)
set "OUT=%USERPROFILE%\BattleBenchmark\run-%RANDOM%-%RANDOM%"
mkdir "%OUT%"
"%ENGINE%" --path . --rendering-method gl_compatibility --resolution 1280x720 --disable-vsync res://game/labs/benchmark/BattleBenchmark.tscn -- --matrix "--out=%OUT%" >"%OUT%\run.log" 2>&1
set "RESULT=%ERRORLEVEL%"
echo Results: "%OUT%"
popd
exit /b %RESULT%
