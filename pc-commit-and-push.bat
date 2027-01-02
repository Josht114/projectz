@echo off
rem End-of-session script: commit and push the changes in every project.
rem Checks every git repo in this folder (and one level down, e.g. Dicez\DiceGameProject),
rem skipping the backup folder. Files in each project's .gitignore are left out.
rem Stop the servers first so saves are written and nothing changes mid-commit.
setlocal

rem Run from a temporary copy: syncing projectz can replace this very file,
rem and cmd breaks if a batch file changes while it runs.
set "RUNCOPY=%TEMP%\pc-commit-and-push.running.bat"
if /i not "%~1"=="--run" (
  cd /d "%~dp0"
  copy /y "%~f0" "%RUNCOPY%" >nul || (echo Could not write to %TEMP% & pause & exit /b 1)
  "%RUNCOPY%" --run
)

set "MSG="
set /p "MSG=Commit message (Enter for default): "
if not defined MSG set "MSG=Changes from %COMPUTERNAME%, %date% %time:~0,5%"

set "FAILED="
rem This folder itself is the projectz repo (the pc- and laptop- setup files).
if exist ".git" call :sync "."
for /d %%D in (*) do if /i not "%%D"=="backup" (
  if exist "%%D\.git" (
    call :sync "%%D"
  ) else (
    for /d %%S in ("%%D\*") do if exist "%%S\.git" call :sync "%%S"
  )
)

echo.
if defined FAILED (
  echo Finished, but some projects had problems:%FAILED%
  echo Scroll up for the messages.
) else (
  echo Done. Everything is committed and pushed.
)
pause
exit /b 0

:sync
set "REPO=%~1"
set "LABEL=%REPO%"
set "ADDONLY="
rem In projectz only ever add the setup files, never the project folders around them.
if "%REPO%"=="." (
  set "LABEL=projectz"
  set ADDONLY=-- "pc-*" "laptop-*"
)
echo.
echo -- %LABEL%

git -C "%REPO%" add -A %ADDONLY% || (set "FAILED=%FAILED% %LABEL%" & exit /b 0)
git -C "%REPO%" diff --cached --quiet
if errorlevel 1 (
  git -C "%REPO%" status --short
  git -C "%REPO%" commit -q -m "%MSG%" || (set "FAILED=%FAILED% %LABEL%" & exit /b 0)
  echo    committed
) else (
  echo    nothing new to commit
)

git -C "%REPO%" rev-parse --abbrev-ref @{u} >nul 2>&1
if errorlevel 1 (
  echo    no GitHub remote - committed locally only
  exit /b 0
)

rem Only push when there is something GitHub doesn't have yet.
set "AHEAD=0"
for /f %%N in ('git -C "%REPO%" rev-list --count @{u}..HEAD') do set "AHEAD=%%N"
if "%AHEAD%"=="0" (
  echo    already up to date on GitHub
  exit /b 0
)
git -C "%REPO%" pull -q --rebase || (echo    ! pull failed - fix this one by hand & set "FAILED=%FAILED% %LABEL%" & exit /b 0)
git -C "%REPO%" push -q || (echo    ! push failed & set "FAILED=%FAILED% %LABEL%" & exit /b 0)
echo    pushed %AHEAD% commit(s)
exit /b 0
