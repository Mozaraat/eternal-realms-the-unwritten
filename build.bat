@echo off
setlocal
REM Usage: set GODOT=C:\path\to\godot.exe  then run build.bat
if not defined GODOT set "GODOT=godot"
if exist "%GODOT%" goto :godot_ready
where "%GODOT%" >nul 2>nul
if not errorlevel 1 goto :godot_ready
if exist "%USERPROFILE%\OneDrive\Desktop\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" set "GODOT=%USERPROFILE%\OneDrive\Desktop\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
	echo ERROR: Godot was not found. Set GODOT to the Godot 4.7.2 executable.
	exit /b 1
)

:godot_ready
pushd "%~dp0"
if errorlevel 1 (
	echo ERROR: Could not enter the project directory.
	exit /b 1
)

if not exist "build\windows" mkdir "build\windows"
echo == Importing project resources ==
call "%GODOT%" --headless --path "%CD%" --import
if errorlevel 1 (
	set "BUILD_STAGE=resource import"
	goto :failed
)

echo == Exporting Windows Desktop ==
call "%GODOT%" --headless --path "%CD%" --export-release "Windows Desktop" "build\windows\EternalRealms.exe"
if errorlevel 1 (
	set "BUILD_STAGE=Windows export"
	goto :failed
)

if not exist "build\windows\EternalRealms.exe" (
	set "BUILD_STAGE=Windows artifact verification"
	goto :failed
)
for %%I in ("build\windows\EternalRealms.exe") do if %%~zI LEQ 0 (
	set "BUILD_STAGE=empty Windows artifact verification"
	goto :failed
)
call "build\windows\EternalRealms.exe" --version
if errorlevel 1 (
	set "BUILD_STAGE=exported executable smoke test"
	goto :failed
)

echo Build succeeded: build\windows\EternalRealms.exe
popd
exit /b 0

:failed
echo ERROR: Build failed during %BUILD_STAGE%.
popd
exit /b 1
