@echo off
rem Pull the latest changes from GitHub for every project in this folder, with a colourful summary,
rem then restart any running server whose own server code changed. Page, data and front-end changes
rem don't need a restart: the servers read those from disk on every request, so just refresh the page.
rem laptop-start-all.bat runs this with --pull-only and then starts the servers itself.
cd /d "%~dp0"
setlocal
set "HERE=%~dp0"

rem Colours (ANSI escape codes)
for /f %%a in ('echo prompt $E ^| cmd') do set "ESC=%%a"
set "R=%ESC%[0m"
set "BOLD=%ESC%[1m"
set "DIM=%ESC%[90m"
set "RED=%ESC%[91m"
set "GRN=%ESC%[92m"
set "YEL=%ESC%[93m"
set "BLU=%ESC%[94m"
set "MAG=%ESC%[95m"
set "CYN=%ESC%[96m"

set "COUNT_OK=0"
set "COUNT_NEW=0"
set "COUNT_FAIL=0"
set "FAILED="

echo.
echo   %MAG%%BOLD%=====================================================%R%
echo   %CYN%%BOLD%      PULLING THE LATEST CHANGES FROM GITHUB%R%
echo   %MAG%%BOLD%=====================================================%R%

for /d %%D in (*) do if exist "%%D\.git" call :pullrepo "%%D"

echo.
echo   %MAG%%BOLD%-----------------------------------------------------%R%
echo   %BOLD%Summary:%R%  %YEL%%COUNT_NEW% updated%R%  %DIM%/%R%  %GRN%%COUNT_OK% already up to date%R%  %DIM%/%R%  %RED%%COUNT_FAIL% failed%R%
if defined FAILED echo   %RED%Could not update:%FAILED%%R% %DIM%- they keep the code you have%R%
echo   %MAG%%BOLD%-----------------------------------------------------%R%

if /i "%~1"=="--pull-only" (endlocal & exit /b)

echo.
echo   %BOLD%Servers%R%
call :checkserver Jplanner Jplanner 5178 "server.py"
call :checkserver GrappleWiki grapplewiki 8417 "server.js pagefile.js package.json package-lock.json"
call :checkserver Sarivalto sarivalto 8765 "tools/serve.py"
echo.
echo   %GRN%%BOLD%All done.%R% Refresh any open pages to see the changes.
echo.
endlocal
pause
exit /b


rem ---- Pull one project and report what changed -------------------------
:pullrepo
set "P=%~1"
set "OLD="
set "NEW="
set "BR="
set "DIRTY=0"
for /f %%h in ('git -C "%P%" rev-parse HEAD 2^>nul') do set "OLD=%%h"
for /f %%b in ('git -C "%P%" branch --show-current 2^>nul') do set "BR=%%b"
rem remembered for the server check: OLD_<folder> and NEW_<folder>
set "OLD_%P%=%OLD%"
set "NEW_%P%="
echo.
echo   %CYN%%BOLD%^> %P%%R%  %DIM%[%BR%]%R%

git -C "%P%" pull --ff-only -q 2>"%TEMP%\update-all-pull.txt"
if not errorlevel 1 goto pulled
set /a COUNT_FAIL+=1
set "FAILED=%FAILED% %P%"
echo     %RED%%BOLD%X FAILED%R%  %RED%git said:%R%
for /f "usebackq delims=" %%e in ("%TEMP%\update-all-pull.txt") do echo       %DIM%%%e%R%
goto dirty

:pulled
for /f %%h in ('git -C "%P%" rev-parse HEAD') do set "NEW=%%h"
set "NEW_%P%=%NEW%"
if not "%OLD%"=="%NEW%" goto updated
set /a COUNT_OK+=1
echo     %GRN%%BOLD%OK%R%  %GRN%already up to date%R%
goto dirty

:updated
set /a COUNT_NEW+=1
set "N=?"
for /f %%n in ('git -C "%P%" rev-list --count %OLD%..%NEW%') do set "N=%%n"
echo     %YEL%%BOLD%UPDATED%R%  %YEL%%N% new commit^(s^):%R%
git -C "%P%" --no-pager log --color=always --pretty=format:"      %%C(yellow)%%h%%C(reset)  %%<(70,trunc)%%s  %%C(brightblack)- %%an, %%ar%%C(reset)" %OLD%..%NEW%
echo.
echo     %DIM%Files changed:%R%
git -C "%P%" --no-pager diff --color=always --stat=70 --stat-count=15 %OLD% %NEW%

:dirty
for /f %%c in ('git -C "%P%" status --porcelain ^| find /c /v ""') do set "DIRTY=%%c"
if not "%DIRTY%"=="0" echo     %MAG%note:%R% %DIRTY% uncommitted local change^(s^) in this project
exit /b


rem ---- Restart one server if its own code changed --------------------------
rem :checkserver <name> <folder> <port> "<server files, space separated>"
:checkserver
set "SN=%~1"
set "SD=%~2"
set "SPORT=%~3"
set "SFILES=%~4"
set "PAD=%SN%            "
set "PAD=%PAD:~0,12%"
call set "O=%%OLD_%SD%%%"
call set "N=%%NEW_%SD%%%"
set "PID="
for /f "tokens=5" %%p in ('netstat -ano ^| findstr /r /c:":%SPORT% .*LISTENING"') do set "PID=%%p"
set "STATE=%DIM%not running%R%"
if defined PID set "STATE=%GRN%running%R%"

if not defined N goto nochange
if "%O%"=="%N%" goto nochange
set "CODE=0"
for /f %%c in ('git -C "%SD%" diff --name-only %O% %N% -- %SFILES% ^| find /c /v ""') do set "CODE=%%c"
if "%CODE%"=="0" (
  echo     %BLU%%PAD%%R% %STATE%  %CYN%updated, no restart needed%R% %DIM%- refresh the page%R%
  exit /b
)
if not defined PID (
  echo     %BLU%%PAD%%R% %STATE%  %YEL%server code changed%R% %DIM%- it will use the new code when you start it%R%
  exit /b
)

rem Stop it and leave a flag: laptop-run-server.bat sees the flag and starts it again in its tab
set "FLAG=%TEMP%\projects-restart-%SN%.flag"
type nul > "%FLAG%"
taskkill /PID %PID% /F >nul 2>nul
set "TRIES=0"
:waitflag
ping -n 2 127.0.0.1 >nul
if not exist "%FLAG%" goto restarted
set /a TRIES+=1
if %TRIES% lss 4 goto waitflag
rem Nobody picked the flag up (the server wasn't started by laptop-run-server.bat): start it in a new tab
del "%FLAG%" >nul 2>nul
where wt.exe >nul 2>nul
if errorlevel 1 (start "%SN% server" cmd /k "%HERE%laptop-run-server.bat" %SN%) else (wt -w servers nt --title "%SN%" --suppressApplicationTitle -d "%HERE%." cmd /k "%HERE%laptop-run-server.bat" %SN%)
:restarted
echo     %BLU%%PAD%%R% %YEL%%BOLD%RESTARTED%R%  %YEL%server code changed:%R%
for /f "delims=" %%f in ('git -C "%SD%" diff --name-only %O% %N% -- %SFILES%') do echo       %DIM%%%f%R%
exit /b

:nochange
echo     %BLU%%PAD%%R% %STATE%  %DIM%no changes%R%
exit /b
