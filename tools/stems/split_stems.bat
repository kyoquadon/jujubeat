@echo off
rem Splits every song in the songs folder into stems for the chart recorder.
rem Needs Python from python.org with "Add python.exe to PATH" ticked.
rem Usage: double-click to split everything in ..\songs next to jujubeat.exe,
rem        or drag a song or folder onto this file.

setlocal
set HERE=%~dp0
set VENV=%HERE%.venv
set PY=%VENV%\Scripts\python.exe

rem Setup runs until it has fully succeeded once (marked by ready.txt).
if not exist "%VENV%\ready.txt" (
  echo Setting up the stem splitter. This downloads about 1 GB, one time only.
  if not exist "%PY%" python -m venv "%VENV%" || goto :nopython
  "%PY%" -m pip install --upgrade pip
  rem Plain PyPI: its Windows PyTorch builds are CPU-only, and it avoids the
  rem separate download.pytorch.org server that some networks cannot reach.
  "%PY%" -m pip install --retries 10 --timeout 60 torch torchaudio demucs soundfile || goto :setupfailed
  echo ok> "%VENV%\ready.txt"
)

if "%~1"=="" (
  "%PY%" "%HERE%split_stems.py" "%HERE%..\songs"
) else (
  "%PY%" "%HERE%split_stems.py" %*
)
echo.
pause
exit /b

:nopython
echo Python was not found. Install Python from python.org and tick "Add python.exe to PATH".
pause
exit /b 1

:setupfailed
echo.
echo Setup did not finish, usually because the internet connection dropped.
echo Run split_stems.bat again to continue where it stopped.
pause
exit /b 1
