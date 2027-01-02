@echo off
rem Commit every change in every project and push it to GitHub.
rem   - Projects come from the list in projects.html, plus any other git repo in this folder.
rem   - A project that is not on this machine is reported and skipped.
rem   - Files in each project's .gitignore are left out.
rem Asks for a commit message (Enter for a default), or give one:  commit-and-push.bat "Tidy up"
rem Stop the servers first so saves are written and nothing changes mid-commit.
setlocal EnableExtensions DisableDelayedExpansion

rem Run from a temporary copy: syncing projectz can replace this very file,
rem and cmd breaks if a batch file changes while it runs.
set "RUNCOPY=%TEMP%\commit-and-push.running.bat"
if /i not "%~1"=="--run" (
  cd /d "%~dp0"
  copy /y "%~f0" "%RUNCOPY%" >nul || (echo Could not write to %TEMP% & pause & exit /b 1)
  "%RUNCOPY%" --run %1
)
set "GIT_TERMINAL_PROMPT=0"

for /f %%E in ('echo prompt $E^| cmd') do set "ESC=%%E"
set "R=%ESC%[0m"
set "BOLD=%ESC%[1m"
set "DIM=%ESC%[90m"
set "RED=%ESC%[91m"
set "GREEN=%ESC%[92m"
set "YELLOW=%ESC%[93m"
set "CYAN=%ESC%[96m"
set "MAG=%ESC%[95m"
set "G0=%ESC%(0"
set "G1=%ESC%(B"

echo.
echo  %MAG%%G0%lqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqk%G1%%R%
echo  %MAG%%G0%x%G1%%R%  %BOLD%PROJECTS%R%  %DIM%%G0%~%G1%  commit ^& push%R%                         %MAG%%G0%x%G1%%R%
echo  %MAG%%G0%mqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqj%G1%%R%
echo.

set "MSG=%~2"
if not defined MSG set /p "MSG=  Commit message (Enter for default): "
if not defined MSG set "MSG=Changes from %COMPUTERNAME%, %date% %time:~0,5%"
rem The message goes through a file so quotes, & and other symbols in it can't break anything.
set "MSGFILE=%TEMP%\projects-commit-msg.txt"
set "GITLOG=%TEMP%\projects-commit-git.log"
set "LIST=%TEMP%\projects-commit-list.txt"
setlocal EnableDelayedExpansion
> "%MSGFILE%" echo(!MSG!
endlocal

set /a COMMITTED=0, PUSHED=0, CLEAN=0, MISSING=0, FAILN=0
set "FAILED="
set "LOCALONLY="

rem projectz (this folder) first, then the list, then any other repo found here.
if exist ".git" call :sync "projectz" "."
powershell -NoProfile -Command "$h = [IO.File]::ReadAllText((Join-Path $PWD 'projects.html')); $m = [regex]::Match($h, '(?s)id=.project-data.>(.*?)</script>'); foreach ($p in ($m.Groups[1].Value | ConvertFrom-Json)) { $p.name + '|' + ($p.folders -join ';') }" > "%LIST%" 2>nul
for %%F in ("%LIST%") do if %%~zF==0 echo   %RED%Could not read the project list in projects.html - using the folders found here.%R%
for /f "usebackq tokens=1,2 delims=|" %%A in ("%LIST%") do call :listed "%%A" "%%B"
for /d %%D in (*) do call :extra "%%D"

echo.
echo  %DIM%%G0%qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq%G1%%R%
echo   %YELLOW%%COMMITTED% committed%R%  %CYAN%%PUSHED% pushed%R%  %GREEN%%CLEAN% nothing to do%R%  %DIM%%MISSING% not on this machine%R%  %RED%%FAILN% failed%R%
if defined LOCALONLY echo   %YELLOW%Saved on this machine only, not linked to GitHub:%LOCALONLY%%R%
if defined FAILED echo   %RED%Needs a look:%FAILED%%R%
echo.
rem Refresh the uncommitted changes shown on the projects page (the check lives in update-and-run.bat).
if exist update-and-run.bat powershell -NoProfile -Command "$watch = $false; $t = [IO.File]::ReadAllText((Join-Path $PWD 'update-and-run.bat')); iex $t.Substring($t.LastIndexOf('#STATUS#'))"
del "%MSGFILE%" "%GITLOG%" "%LIST%" >nul 2>&1
pause
exit /b 0


rem =====================================================================
rem A project from the list:  name  folder;folder
:listed
set "FOLDERS=%~2"
set "DIR="
for %%F in ("%FOLDERS:;=" "%") do if not defined DIR if exist "%%~F\" set "DIR=%%~F"
if not defined DIR (
  set /a MISSING+=1
  echo.
  echo   %DIM%^> %~1   not on this machine%R%
  exit /b 0
)
set "SEEN_%DIR%=1"
call :sync "%~1" "%DIR%"
exit /b 0

rem Any other folder that is a git repo, or holds some one level down.
:extra
set "SEEN="
call set "SEEN=%%SEEN_%~1%%"
if "%SEEN%"=="1" exit /b 0
if /i "%~1"=="backup" exit /b 0
if exist "%~1\.git" (
  call :sync "%~1" "%~1"
  exit /b 0
)
for /d %%S in ("%~1\*") do if exist "%%S\.git" call :sync "%%~nxS" "%%S"
exit /b 0

rem Commit and push one repo:  name  folder
:sync
set "BR="
set "DID="
set "ONLY="
echo.
if not exist "%~2\.git" (
  echo   %DIM%^> %~1   here, but not a git repo%R%
  exit /b 0
)
for /f "delims=" %%B in ('git -C "%~2" branch --show-current 2^>nul') do set "BR=%%B"
echo   %CYAN%%BOLD%^> %~1%R%  %DIM%%BR%%R%
rem In projectz only ever add the three setup files, never the project folders around them.
if "%~2"=="." set "ONLY=-- update-and-run.bat commit-and-push.bat projects.html"

rem Never commit a half-finished merge or rebase, with its conflict markers in the files.
set "BUSY="
for /f "delims=" %%L in ('git -C "%~2" ls-files -u') do set "BUSY=1"
for %%G in (MERGE_HEAD CHERRY_PICK_HEAD rebase-merge rebase-apply) do if exist "%~2\.git\%%G" set "BUSY=1"
if defined BUSY (
  type nul > "%GITLOG%"
  call :fail "%~1" "skipped - it has an unfinished merge, finish that first"
  exit /b 0
)

git -C "%~2" add -A %ONLY% >"%GITLOG%" 2>&1
if errorlevel 1 (
  call :fail "%~1" "could not add the changes"
  exit /b 0
)
git -C "%~2" diff --cached --quiet
if not errorlevel 1 goto push
set "N=0"
for /f %%C in ('git -C "%~2" diff --cached --name-only ^| find /c /v ""') do set "N=%%C"
for /f "tokens=1* delims=:" %%A in ('git -C "%~2" diff --cached --name-status ^| findstr /n "^"') do if %%A leq 15 echo       %%B
if %N% gtr 15 echo       %DIM%...%N% files in all%R%
git -C "%~2" commit -q -F "%MSGFILE%" >"%GITLOG%" 2>&1
if errorlevel 1 (
  call :fail "%~1" "commit failed"
  exit /b 0
)
set "DID=1"
set /a COMMITTED+=1
echo     %GREEN%committed %N% file(s)%R%

:push
git -C "%~2" rev-parse @{u} >nul 2>&1
if errorlevel 1 goto nolink
set "AHEAD=0"
for /f %%N in ('git -C "%~2" rev-list --count @{u}..HEAD') do set "AHEAD=%%N"
if "%AHEAD%"=="0" (
  set /a CLEAN+=1
  echo     %GREEN%nothing to commit or push%R%
  exit /b 0
)
git -C "%~2" push -q >"%GITLOG%" 2>&1
if not errorlevel 1 goto pushed
rem GitHub may have newer commits: bring them in first, then try again.
git -C "%~2" fetch -q >nul 2>&1
set "BEHIND=0"
for /f %%N in ('git -C "%~2" rev-list --count HEAD..@{u}') do set "BEHIND=%%N"
if "%BEHIND%"=="0" (
  call :fail "%~1" "push failed - your commit is safe on this machine"
  exit /b 0
)
echo     %YELLOW%GitHub has newer commits, bringing them in first%R%
git -C "%~2" rebase -q @{u} >"%GITLOG%" 2>&1
if errorlevel 1 (
  git -C "%~2" rebase --abort >nul 2>&1
  call :fail "%~1" "clashes with GitHub - your commit is safe on this machine"
  exit /b 0
)
git -C "%~2" push -q >"%GITLOG%" 2>&1
if errorlevel 1 (
  call :fail "%~1" "push failed - your commit is safe on this machine"
  exit /b 0
)
:pushed
set /a PUSHED+=1
echo     %CYAN%pushed %AHEAD% commit(s)%R%
exit /b 0

:nolink
if defined DID (
  set "LOCALONLY=%LOCALONLY% %~1"
  echo     %YELLOW%not pushed: this branch is not linked to GitHub%R%
) else (
  set /a CLEAN+=1
  echo     %GREEN%nothing to commit%R% %DIM%- not linked to GitHub%R%
)
exit /b 0

:fail
set /a FAILN+=1
set "FAILED=%FAILED% %~1"
echo     %RED%%~2%R%
if exist "%GITLOG%" for /f "delims=" %%L in ('findstr /v /b "hint: warning:" "%GITLOG%"') do echo       %DIM%%%L%R%
exit /b 0
