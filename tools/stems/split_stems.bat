@echo off
rem Splits every song in the songs folder into stems for the chart recorder.
rem First run sets up Python packages (needs Python 3.12 from python.org,
rem with "Add python.exe to PATH" ticked during install).
rem Usage: double-click to split everything in ..\..\songs next to jujubeat.exe,
rem        or drag a song or folder onto this file.

setlocal
set HERE=%~dp0
set VENV=%HERE%.venv

if not exist "%VENV%\Scripts\python.exe" (
  echo Setting up the stem splitter, one time only. This downloads about 1 GB.
  python -m venv "%VENV%" || goto :nopython
  "%VENV%\Scripts\python.exe" -m pip install --upgrade pip
  "%VENV%\Scripts\python.exe" -m pip install torch torchaudio --index-url https://download.pytorch.org/whl/cpu
  "%VENV%\Scripts\python.exe" -m pip install demucs soundfile
)

if "%~1"=="" (
  "%VENV%\Scripts\python.exe" "%HERE%split_stems.py" "%HERE%..\songs"
) else (
  "%VENV%\Scripts\python.exe" "%HERE%split_stems.py" %*
)
echo.
pause
exit /b

:nopython
echo Python was not found. Install Python 3.10 or newer from python.org and tick "Add python.exe to PATH".
pause
