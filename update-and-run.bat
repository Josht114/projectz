@echo off
rem Pull the latest changes for every project, then start the servers.
rem   - Projects come from the list in projects.html, plus any other git repo in this folder.
rem   - A project that is not on this machine is reported and skipped.
rem   - Everything opens in one Windows Terminal window called "projects": a summary tab,
rem     then a tab for each server. Close a tab to stop that server.
rem   - A server that is already running is left alone, unless the update changed its own code:
rem     then it is restarted.
setlocal EnableExtensions EnableDelayedExpansion

rem ---- Re-open inside Windows Terminal as the first tab ----
rem This runs from a temporary copy, because pulling projectz can replace this very
rem file and cmd breaks if a batch file changes while it runs. An update to this
rem script therefore takes effect the next time it is started.
set "USEWT="
where wt >nul 2>&1 && set "USEWT=1"
set "RUNCOPY=%TEMP%\update-and-run.running.bat"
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
set "GIT_TERMINAL_PROMPT=0"

rem ---- Colours and line drawing (plain ASCII here; Terminal turns it into boxes and dots) ----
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
set "DOT=%G0%`%G1%"
set "MID=%G0%~%G1%"

set /a REPOS=0, UPDATED=0, FAILED=0, MISSING=0, DIRTYN=0, SRVN=0, NEWSRV=0, RUNNING=0
set "LIST=%TEMP%\projects-list.txt"
set "SRVLIST=%TEMP%\projects-servers.txt"
set "RESULTS=%TEMP%\projects-results.txt"
set "GITLOG=%TEMP%\projects-git.log"
type nul > "%SRVLIST%"
type nul > "%RESULTS%"

cls
echo.
echo  %MAG%%G0%lqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqk%G1%%R%
echo  %MAG%%G0%x%G1%%R%  %BOLD%PROJECTS%R%  %DIM%%MID%%DIM%  update ^& run%R%                           %MAG%%G0%x%G1%%R%
echo  %MAG%%G0%mqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqj%G1%%R%
echo   %DIM%%date%  %time:~0,5%   %MID%%DIM%   %COMPUTERNAME%   %MID%%DIM%   %CD%%R%

rem ---- 1. Pull ----
echo.
echo  %MAG%%DOT%%R% %BOLD%Pulling from GitHub%R%
echo.
rem projectz (this folder) goes first, so the project list below is the latest one.
if exist ".git" call :repo "projectz" "."

powershell -NoProfile -Command "$h = [IO.File]::ReadAllText((Join-Path $PWD 'projects.html')); $m = [regex]::Match($h, '(?s)id=.project-data.>(.*?)</script>'); foreach ($p in ($m.Groups[1].Value | ConvertFrom-Json)) { $a = @($p.name, ($p.folders -join ';'), '-', '-', '-'); if ($p.port) { $a[2] = $p.port }; if ($p.run) { $a[3] = $p.run }; if ($p.serverFiles) { $a[4] = $p.serverFiles -join ' ' }; $a -join '|' }" > "%LIST%" 2>nul
for %%F in ("%LIST%") do if %%~zF==0 echo   %RED%Could not read the project list in projects.html - using the folders found here.%R%
for /f "usebackq tokens=1-5 delims=|" %%A in ("%LIST%") do call :listed "%%A" "%%B" "%%C" "%%D" "%%E"
for /d %%D in (*) do call :extra "%%D"

rem ---- 2. Servers ----
echo.
echo  %MAG%%DOT%%R% %BOLD%Servers%R%
echo.
for /f "usebackq tokens=1-7 delims=|" %%A in ("%SRVLIST%") do call :serve "%%A" "%%B" "%%C" "%%D" "%%E" "%%F" "%%G"
if %SRVN%==0 echo   %DIM%no servers for the projects on this machine%R%
if %NEWSRV% gtr 0 (
  echo   %DIM%waiting for the servers to start...%R%
  ping -n 5 127.0.0.1 >nul
  echo.
)
for /f "usebackq tokens=1-3 delims=|" %%A in ("%RESULTS%") do call :check "%%A" "%%B" "%%C"

rem ---- 3. Uncommitted changes, for the projects page ----
rem Check once now, then keep checking from a tab. Exit code 7 means a tab is already doing that.
powershell -NoProfile -Command "$watch = $false; $t = [IO.File]::ReadAllText((Join-Path $env:TEMP 'update-and-run.running.bat')); iex $t.Substring($t.LastIndexOf('#STATUS#'))"
if not %errorlevel%==7 call :watchtab

rem ---- 4. Summary ----
echo.
echo  %DIM%%G0%qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq%G1%%R%
set "SEP=  %DIM%%MID%%R%  "
set "S=  %BOLD%%REPOS%%R% repos%SEP%%CYAN%%UPDATED% updated%R%"
if %FAILED% gtr 0 (set "S=!S!%SEP%%RED%%FAILED% need a look%R%") else (set "S=!S!%SEP%%GREEN%0 failed%R%")
if %DIRTYN% gtr 0 set "S=!S!%SEP%%YELLOW%%DIRTYN% with local changes%R%"
if %MISSING% gtr 0 set "S=!S!%SEP%%DIM%%MISSING% not on this machine%R%"
set "S=!S!%SEP%%GREEN%%RUNNING%/%SRVN% servers up%R%"
echo !S!
echo.
echo   %DIM%Each server has its own tab - close a tab to stop that server.%R%
echo   %DIM%Done for the day? Run%R% commit-and-push.bat %DIM%to save everything to GitHub.%R%
echo.
if exist "%ROOT%projects.html" start "" "%ROOT%projects.html"
del "%LIST%" "%SRVLIST%" "%RESULTS%" "%GITLOG%" >nul 2>&1
if not defined USEWT pause
exit /b 0


rem =====================================================================
rem A project from the list:  name  folder;folder  port  command  server files
:listed
set "NAME=%~1"
set "FOLDERS=%~2"
set "DIR="
for %%F in ("%FOLDERS:;=" "%") do if not defined DIR if exist "%%~F\" set "DIR=%%~F"
if not defined DIR (
  set /a MISSING+=1
  call :row "%NAME%" "" "%DIM%" "not on this machine"
  exit /b 0
)
set "SEEN_%DIR%=1"
call :repo "%NAME%" "%DIR%"
if not "%~3"=="-" >>"%SRVLIST%" echo %NAME%^|%DIR%^|%~3^|%~4^|%~5^|%OLD%^|%NEW%
exit /b 0

rem Any other folder: pull it if it is a git repo (or holds some one level down),
rem and start the first server in its .claude\launch.json if it has one.
:extra
set "KEY=SEEN_%~1"
if defined !KEY! exit /b 0
if /i "%~1"=="backup" exit /b 0
if exist "%~1\.git" (
  call :repo "%~1" "%~1"
  call :launch "%~1"
  exit /b 0
)
if exist "%~1\.claude\launch.json" (
  call :launch "%~1"
  exit /b 0
)
for /d %%S in ("%~1\*") do (
  if exist "%%S\.git" call :repo "%%~nxS" "%%S"
  if exist "%%S\.claude\launch.json" call :launch "%%S"
)
exit /b 0

:launch
if not exist "%~1\.claude\launch.json" exit /b 0
for /f "usebackq tokens=1,* delims=|" %%A in (`powershell -NoProfile -Command "try { $c = (Get-Content -Raw '%~1\.claude\launch.json' | ConvertFrom-Json).configurations[0]; if ($c.port -and $c.runtimeExecutable) { '' + $c.port + '|' + ((@($c.runtimeExecutable) + @($c.runtimeArgs)) -join ' ') } } catch {}"`) do (
  >>"%SRVLIST%" echo %~nx1^|%~1^|%%A^|%%B^|-^|-^|-
)
exit /b 0

rem Pull one repo:  name  folder.  Leaves the commits before and after in OLD and NEW.
:repo
set "OLD=-"
set "NEW=-"
set "BR="
set "NOTE="
set "DIRTY="
if not exist "%~2\.git" (
  call :row "%~1" "" "%DIM%" "here, but not a git repo"
  exit /b 0
)
set /a REPOS+=1
for /f "delims=" %%B in ('git -C "%~2" branch --show-current 2^>nul') do set "BR=%%B"
for /f %%L in ('git -C "%~2" status --porcelain --untracked-files^=no 2^>nul') do set "DIRTY=1"
if defined DIRTY (
  set /a DIRTYN+=1
  set "NOTE=  %YELLOW%%MID%%YELLOW% local changes kept%R%"
)
git -C "%~2" rev-parse @{u} >nul 2>&1
if errorlevel 1 (
  call :row "%~1" "%BR%" "%DIM%" "branch not linked to GitHub - skipped%NOTE%"
  exit /b 0
)
git -C "%~2" fetch -q >"%GITLOG%" 2>&1
if errorlevel 1 (
  call :failrow "%~1" "could not fetch from GitHub"
  exit /b 0
)
for /f %%H in ('git -C "%~2" rev-parse HEAD') do set "OLD=%%H"
set "NEW=%OLD%"
set "BEHIND=0"
set "AHEAD=0"
for /f %%N in ('git -C "%~2" rev-list --count HEAD..@{u}') do set "BEHIND=%%N"
for /f %%N in ('git -C "%~2" rev-list --count @{u}..HEAD') do set "AHEAD=%%N"
if not "%AHEAD%"=="0" set "NOTE=%NOTE%  %YELLOW%%MID%%YELLOW% %AHEAD% not pushed yet%R%"
if "%BEHIND%"=="0" (
  call :row "%~1" "%BR%" "%GREEN%" "up to date%NOTE%"
  exit /b 0
)
rem Fast-forward if possible: that never touches local changes. If it can't and there are
rem uncommitted changes, leave the project alone rather than risk a half-merged file.
git -C "%~2" merge -q --ff-only @{u} >"%GITLOG%" 2>&1
if not errorlevel 1 goto repo_done
if defined DIRTY (
  call :failrow "%~1" "not updated - %BEHIND% new commit(s) overlap your uncommitted changes"
  exit /b 0
)
rem No uncommitted changes, but commits that were never pushed: replay them on top.
git -C "%~2" rebase -q @{u} >"%GITLOG%" 2>&1
if errorlevel 1 (
  git -C "%~2" rebase --abort >nul 2>&1
  call :failrow "%~1" "not updated - your unpushed commits clash with GitHub"
  exit /b 0
)
:repo_done
for /f %%H in ('git -C "%~2" rev-parse HEAD') do set "NEW=%%H"
set /a UPDATED+=1
call :row "%~1" "%BR%" "%CYAN%" "+%BEHIND% new commit(s)%NOTE%"
git -C "%~2" --no-pager log -5 --color=always "--pretty=tformat:       %%C(yellow)%%h%%C(reset) %%<(60,trunc)%%s %%C(brightblack)%%ar%%C(reset)" %OLD%..@{u}
if %BEHIND% gtr 5 echo        %DIM%...and more%R%
exit /b 0

:failrow
set /a FAILED+=1
call :row "%~1" "%BR%" "%RED%" "%~2"
if exist "%GITLOG%" for /f "delims=" %%L in ('findstr /v /b "hint: warning:" "%GITLOG%"') do echo        %DIM%%%L%R%
exit /b 0

rem Row:  name  branch  colour  status
:row
set "RN=%~1                          "
set "RB=%~2                  "
echo   %~3%DOT%%R%  %BOLD%!RN:~0,20!%R% %DIM%!RB:~0,17!%R% %~3%~4%R%
exit /b 0

rem Start or restart a server if needed:  name folder port command serverfiles old new
:serve
set /a SRVN+=1
set "NAME=%~1"
set "DIR=%~2"
set "PORT=%~3"
set "RUN=%~4"
set "FLAG=%TEMP%\projects-restart-%PORT%.flag"
set "PID="
for /f "tokens=5" %%P in ('netstat -ano ^| findstr /R /C:":%PORT% .*LISTENING"') do set "PID=%%P"
if not defined PID goto startserver
set "CODE="
if not "%~5"=="-" if not "%~6"=="%~7" for /f "delims=" %%L in ('git -C "%DIR%" diff --name-only %~6 %~7 -- %~5') do set "CODE=1"
if not defined CODE (
  >>"%RESULTS%" echo %NAME%^|%PORT%^|was already up
  exit /b 0
)
rem Its own code changed. Only stop it if it really is a Python or Node server.
set "IMG="
for /f "tokens=1" %%I in ('tasklist /FI "PID eq %PID%" /NH') do set "IMG=%%I"
if /i not "%IMG%"=="python.exe" if /i not "%IMG%"=="node.exe" (
  >>"%RESULTS%" echo %NAME%^|%PORT%^|old code - restart it yourself
  exit /b 0
)
echo   %DIM%restarting %R%%NAME%%DIM%: its server code changed%R%
rem The server's tab sees the flag and starts it again.
type nul > "%FLAG%"
taskkill /PID %PID% /F >nul 2>&1
set /a NEWSRV+=1
for /l %%T in (1,1,4) do if exist "%FLAG%" ping -n 2 127.0.0.1 >nul
if not exist "%FLAG%" (
  >>"%RESULTS%" echo %NAME%^|%PORT%^|restarted with the new code
  exit /b 0
)
rem It was not started by this script, so nobody picked the flag up: open a tab for it.

:startserver
del "%FLAG%" >nul 2>&1
for /f "tokens=1" %%X in ("%RUN%") do set "EXE=%%X"
where "%EXE%" >nul 2>&1
if errorlevel 1 (
  >>"%RESULTS%" echo %NAME%^|%PORT%^|%EXE% is not installed on this machine
  exit /b 0
)
echo   %DIM%opening a tab for %R%%NAME%
set /a NEWSRV+=1
rem A small loop file per server, so that a later update can restart it in the same tab.
set "LOOP=%TEMP%\projects-server-%PORT%.bat"
(
  echo @echo off
  echo :loop
  echo echo %NAME%   http://localhost:%PORT%
  echo %RUN%
  echo if not exist "%FLAG%" goto stopped
  echo del "%FLAG%"
  echo echo Restarting with the latest code...
  echo goto loop
  echo :stopped
  echo echo %NAME% stopped.
) > "%LOOP%"
if defined USEWT (
  wt -w projects new-tab --title "%NAME% :%PORT%" --suppressApplicationTitle --tabColor "#2f9e44" -d "%ROOT%%DIR%" cmd /k "%LOOP%"
  rem a moment between tabs so they open in order
  ping -n 2 127.0.0.1 >nul
) else (
  start "%NAME% (port %PORT%)" /d "%ROOT%%DIR%" cmd /k "%LOOP%"
)
>>"%RESULTS%" echo %NAME%^|%PORT%^|started in a new tab
exit /b 0

rem Open the tab that keeps projects-status.js up to date.
:watchtab
set "WATCH=%TEMP%\projects-watch.bat"
> "%WATCH%" echo @powershell -NoProfile -Command "$watch = $true; $t = [IO.File]::ReadAllText((Join-Path $env:TEMP 'update-and-run.running.bat')); iex $t.Substring($t.LastIndexOf('#STATUS#'))"
if defined USEWT (
  wt -w projects new-tab --title "Git status" --suppressApplicationTitle --tabColor "#e8a200" -d "%ROOT%." cmd /k "%WATCH%"
  ping -n 2 127.0.0.1 >nul
  wt -w projects focus-tab -t 0
) else (
  start "Git status" /min /d "%ROOT%." cmd /k "%WATCH%"
)
exit /b 0

rem Final server row:  name  port  note
:check
set "CN=%~1                    "
set "CU=http://localhost:%~2              "
netstat -ano | findstr /R /C:":%~2 .*LISTENING" >nul
if errorlevel 1 (
  echo   %RED%%DOT%%R%  %BOLD%!CN:~0,20!%R% %CYAN%!CU:~0,24!%R% %RED%not running%R% %DIM%%MID%%DIM% %~3%R%
  exit /b 0
)
set /a RUNNING+=1
echo   %GREEN%%DOT%%R%  %BOLD%!CN:~0,20!%R% %CYAN%!CU:~0,24!%R% %GREEN%running%R% %DIM%%MID%%DIM% %~3%R%
exit /b 0

rem =====================================================================
rem Everything below is PowerShell, never reached by cmd. It writes projects-status.js, which
rem projects.html reads to show uncommitted changes. commit-and-push.bat uses it too.
#STATUS#
$out = Join-Path $PWD 'projects-status.js'
$mutexName = 'Local\projects-status-watch'
function Write-ProjectStatus {
  $html = [IO.File]::ReadAllText((Join-Path $PWD 'projects.html'))
  $list = [regex]::Match($html, '(?s)id=.project-data.>(.*?)</script>').Groups[1].Value | ConvertFrom-Json
  $changes = @{}
  foreach ($p in $list) {
    $dir = $p.folders | Where-Object { Test-Path (Join-Path $_ '.git') } | Select-Object -First 1
    if (-not $dir) { continue }
    # no-optional-locks: never get in the way of git commands you run yourself
    $lines = @(git --no-optional-locks -C $dir status --porcelain --untracked-files=all 2>$null)
    if ($LASTEXITCODE -eq 0) { $changes[$p.name] = $lines.Count }
  }
  $data = @{ time = [DateTimeOffset]::Now.ToUnixTimeMilliseconds(); changes = $changes }
  [IO.File]::WriteAllText("$out.tmp", 'window.projectStatus = ' + ($data | ConvertTo-Json -Compress) + ';')
  Move-Item "$out.tmp" $out -Force
  $changes
}
if (-not $watch) {
  try { $null = Write-ProjectStatus } catch { Write-Host "  Could not check for uncommitted changes: $_" }
  $m = $null
  if ([Threading.Mutex]::TryOpenExisting($mutexName, [ref]$m)) { exit 7 }
  exit 0
}
$first = $false
$mutex = New-Object Threading.Mutex($true, $mutexName, [ref]$first)
if (-not $first) { 'Another tab is already checking.'; exit 0 }
'Checking every project for uncommitted changes, for the projects page.'
'Close this tab to stop.'
$last = $null
while ($true) {
  try {
    $c = Write-ProjectStatus
    $now = (($c.Keys | Sort-Object | Where-Object { $c[$_] } | ForEach-Object { "$_ ($($c[$_]))" }) -join ', ')
    if (-not $now) { $now = 'everything is committed' }
    if ($now -ne $last) { (Get-Date -Format 'HH:mm') + '  ' + $now; $last = $now }
  } catch { "Check failed: $_" }
  Start-Sleep -Seconds 15
}
