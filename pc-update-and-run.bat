@echo off
rem Pull the latest changes from GitHub for every project in this folder,
rem then start the server of every project that has a .claude\launch.json.
rem Everything runs in one Windows Terminal window called "projects":
rem   - the first tab ("Projects") shows a summary of what happened
rem   - each server gets its own tab; close a tab to stop that server
rem Servers that are already running (port in use) are left alone.
setlocal EnableExtensions EnableDelayedExpansion

rem ---- Re-open inside Windows Terminal as the first tab ----
rem This runs from a temporary copy, because pulling projectz can replace this very
rem file and cmd breaks if a batch file changes while it runs. An update to this
rem script therefore takes effect the next time it is started.
set "USEWT="
where wt >nul 2>&1 && set "USEWT=1"
set "RUNCOPY=%TEMP%\pc-update-and-run.running.bat"
if /i not "%~1"=="--tab" (
  cd /d "%~dp0"
  copy /y "%~f0" "%RUNCOPY%" >nul || (echo Could not write to %TEMP% & pause & exit /b 1)
  if defined USEWT (
    wt -w projects new-tab --title "Projects" --suppressApplicationTitle --tabColor "#6741d9" -d "%~dp0." cmd /k "%RUNCOPY%" --tab
    exit /b 0
  )
  "%RUNCOPY%" --tab
)
rem From here on the current folder is the projects folder.
set "ROOT=%CD%"
if not "%ROOT:~-1%"=="\" set "ROOT=%ROOT%\"

rem ---- Colours (Windows Terminal understands ANSI codes) ----
for /f %%E in ('echo prompt $E^| cmd') do set "ESC=%%E"
set "R=%ESC%[0m"
set "BOLD=%ESC%[1m"
set "DIM=%ESC%[90m"
set "RED=%ESC%[91m"
set "GREEN=%ESC%[92m"
set "YELLOW=%ESC%[93m"
set "CYAN=%ESC%[96m"
set "MAG=%ESC%[95m"
rem DEC line-drawing mode: lets plain ASCII letters draw boxes, so cmd never sees Unicode
set "G0=%ESC%(0"
set "G1=%ESC%(B"
set "DOT=%G0%`%G1%"
set "MID=%G0%~%G1%"

set /a REPOS=0, UPDATED=0, FAILED=0, DIRTYN=0, SRVN=0, NEWSRV=0, RUNNING=0
set "SRVLIST=%TEMP%\projects-servers.txt"
set "PULLLOG=%TEMP%\projects-pull.log"
type nul > "%SRVLIST%"

cls
echo.
echo  %MAG%%G0%lqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqk%G1%%R%
echo  %MAG%%G0%x%G1%%R%  %BOLD%PROJECTS%R%  %DIM%%MID%%DIM%  update ^& run%R%                           %MAG%%G0%x%G1%%R%
echo  %MAG%%G0%mqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqj%G1%%R%
echo   %DIM%%date%  %time:~0,5%   %MID%   %CD%%R%

rem ---- 1. Pull every git repo (a project folder, or one level down) ----
echo.
echo  %MAG%%DOT%%R% %BOLD%Pulling from GitHub%R%
echo.
rem This folder itself is the projectz repo (the pc- and laptop- setup files).
if exist ".git" call :pull "."
for /d %%D in (*) do if /i not "%%D"=="backup" (
  if exist "%%D\.git" (
    call :pull "%%D"
  ) else (
    for /d %%S in ("%%D\*") do if exist "%%S\.git" call :pull "%%S"
  )
)

rem ---- 2. Start servers (first configuration in .claude\launch.json) ----
echo.
echo  %MAG%%DOT%%R% %BOLD%Servers%R%
echo.
for /d %%D in (*) do if /i not "%%D"=="backup" (
  if exist "%%D\.claude\launch.json" (
    call :find "%%D"
  ) else (
    for /d %%S in ("%%D\*") do if exist "%%S\.claude\launch.json" call :find "%%S"
  )
)
if %SRVN%==0 echo   %DIM%no servers found%R%

rem Give new servers a few seconds to come up, then check every port.
if %NEWSRV% gtr 0 (
  echo.
  echo   %DIM%waiting for new servers to start...%R%
  ping -n 5 127.0.0.1 >nul
)
echo.
for /f "usebackq tokens=1-3 delims=|" %%A in ("%SRVLIST%") do call :check "%%A" "%%B" "%%C"

rem ---- 3. Summary ----
echo.
echo  %DIM%%G0%qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq%G1%%R%
set "S=  %BOLD%%REPOS%%R% repos  %DIM%%MID%%R%  %CYAN%%UPDATED% updated%R%"
if %FAILED% gtr 0 (set "S=!S!  %DIM%%MID%%R%  %RED%%FAILED% failed%R%") else (set "S=!S!  %DIM%%MID%%R%  %GREEN%0 failed%R%")
if %DIRTYN% gtr 0 set "S=!S!  %DIM%%MID%%R%  %YELLOW%%DIRTYN% with local changes%R%"
set "S=!S!  %DIM%%MID%%R%  %GREEN%%RUNNING%/%SRVN% servers up%R%"
echo !S!
echo.
echo   %DIM%Each server has its own tab - close a tab to stop that server.%R%
echo   %DIM%Done for the day? Run%R% pc-commit-and-push.bat %DIM%to save everything to GitHub.%R%
echo.
start "" "%ROOT%pc-projects.html"
del "%SRVLIST%" "%PULLLOG%" >nul 2>&1
if not defined USEWT pause
exit /b 0


rem =====================================================================
:pull
set /a REPOS+=1
set "REPO=%~1"
set "LABEL=%REPO%"
if "%REPO%"=="." set "LABEL=projectz"
set "BR=?"
for /f "delims=" %%B in ('git -C "%REPO%" rev-parse --abbrev-ref HEAD 2^>nul') do set "BR=%%B"
git -C "%REPO%" rev-parse --abbrev-ref @{u} >nul 2>&1
if errorlevel 1 (
  call :row "%LABEL%" "!BR!" "%DIM%" "no GitHub remote - skipped"
  exit /b 0
)
for /f %%H in ('git -C "%REPO%" rev-parse HEAD') do set "BEFORE=%%H"
set "DIRTY="
for /f %%L in ('git -C "%REPO%" status --porcelain --untracked-files^=no') do set "DIRTY=1"
if defined DIRTY (
  git -C "%REPO%" pull -q --rebase --autostash >"%PULLLOG%" 2>&1
) else (
  git -C "%REPO%" pull -q --ff-only >"%PULLLOG%" 2>&1
)
if errorlevel 1 (
  set /a FAILED+=1
  call :row "%LABEL%" "!BR!" "%RED%" "pull failed - fix this one by hand"
  for /f "usebackq delims=" %%L in ("%PULLLOG%") do echo          %DIM%%%L%R%
  exit /b 0
)
for /f %%H in ('git -C "%REPO%" rev-parse HEAD') do set "AFTER=%%H"
set "NOTE="
if defined DIRTY (
  set /a DIRTYN+=1
  set "NOTE=  %YELLOW%%MID% local changes kept%R%"
)
if "!BEFORE!"=="!AFTER!" (
  call :row "%LABEL%" "!BR!" "%GREEN%" "up to date!NOTE!"
) else (
  set /a UPDATED+=1
  for /f %%N in ('git -C "%REPO%" rev-list --count !BEFORE!..!AFTER!') do set "CNT=%%N"
  call :row "%LABEL%" "!BR!" "%CYAN%" "+!CNT! new commit(s)!NOTE!"
)
exit /b 0

rem Repo row:  %DOT% name  branch  status
:row
set "RN=%~1                          "
set "RB=%~2                "
echo   %~3%DOT%%R%  %BOLD%!RN:~0,20!%R% %DIM%!RB:~0,9!%R% %~3%~4%R%
exit /b 0

rem Read "port|command" from the first configuration in the project's launch.json.
:find
set "FOUND="
for /f "usebackq tokens=1,* delims=|" %%A in (`powershell -NoProfile -Command "try { $c = (Get-Content -Raw '%~1\.claude\launch.json' | ConvertFrom-Json).configurations[0]; if ($c.port -and $c.runtimeExecutable) { '' + $c.port + '|' + ((@($c.runtimeExecutable) + @($c.runtimeArgs)) -join ' ') } } catch {}"`) do (
  set "FOUND=1"
  call :serve "%~nx1" "%~1" "%%A" "%%B"
)
if not defined FOUND echo   %DIM%%MID%  %~nx1: launch.json has no server to start%R%
exit /b 0

:serve
set /a SRVN+=1
set "NAME=%~1"
set "FOLDER=%~2"
set "PORT=%~3"
set "CMD=%~4"
netstat -ano | findstr /R /C:":%PORT% .*LISTENING" >nul
if not errorlevel 1 (
  echo   %DIM%%MID%  %NAME% is already running%R%
  >>"%SRVLIST%" echo %NAME%^|%PORT%^|old
  exit /b 0
)
set /a NEWSRV+=1
echo   %DIM% > opening a tab for %R%%NAME%%DIM%:  %CMD%%R%
if defined USEWT (
  wt -w projects new-tab --title "%NAME% :%PORT%" --suppressApplicationTitle --tabColor "#2f9e44" -d "%ROOT%%FOLDER%" cmd /k %CMD%
  rem a moment between tabs so they open in order
  ping -n 2 127.0.0.1 >nul
) else (
  start "%NAME% (port %PORT%)" /d "%ROOT%%FOLDER%" cmd /k %CMD%
)
>>"%SRVLIST%" echo %NAME%^|%PORT%^|new
exit /b 0

rem Server row:  %DOT% name  url  status
:check
set "CN=%~1                    "
set "CU=http://localhost:%~2              "
netstat -ano | findstr /R /C:":%~2 .*LISTENING" >nul
if errorlevel 1 (
  echo   %RED%%DOT%%R%  %BOLD%!CN:~0,14!%R% %CYAN%!CU:~0,24!%R% %RED%not responding yet - check its tab%R%
  exit /b 0
)
set /a RUNNING+=1
if "%~3"=="new" (
  echo   %GREEN%%DOT%%R%  %BOLD%!CN:~0,14!%R% %CYAN%!CU:~0,24!%R% %GREEN%running%R% %DIM%%MID% started in a new tab%R%
) else (
  echo   %GREEN%%DOT%%R%  %BOLD%!CN:~0,14!%R% %CYAN%!CU:~0,24!%R% %GREEN%running%R% %DIM%%MID% was already up%R%
)
exit /b 0
