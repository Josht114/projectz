@echo off
rem Pull the latest changes from GitHub for every project in this folder, then start the web servers.
rem Opens one Windows Terminal window called "servers": an "Updates" tab with a colourful summary of
rem what each pull brought in, then a cmd tab for each server. Finally opens dashboard.html.
cd /d "%~dp0"

if /i "%~1"=="--run" goto run
where wt.exe >nul 2>nul
if errorlevel 1 goto run
rem Re-run this script inside a Windows Terminal tab so the summary shows there, in colour
wt -w servers nt --title "Updates" --suppressApplicationTitle -d "%~dp0." cmd /k "%~f0" --run
exit /b

:run
setlocal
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
if defined FAILED echo   %RED%Could not update:%FAILED%%R% %DIM%- their servers still start with the code you have%R%
echo   %MAG%%BOLD%-----------------------------------------------------%R%
echo.

echo   %BOLD%Starting servers%R%
echo     %BLU%Jplanner   %R%  http://localhost:5178
echo     %BLU%GrappleWiki%R%  http://localhost:8417
echo     %BLU%Sarivalto  %R%  http://localhost:8765

where wt.exe >nul 2>nul
if errorlevel 1 goto nowt
rem A cmd tab for each server, in the same "servers" window
wt -w servers nt --title "Jplanner" --suppressApplicationTitle -d "%~dp0Jplanner" cmd /k python server.py 5178 ; nt --title "GrappleWiki" --suppressApplicationTitle -d "%~dp0grapplewiki" cmd /k node server.js ; nt --title "Sarivalto" --suppressApplicationTitle -d "%~dp0sarivalto" cmd /k python tools\serve.py 8765
goto started
:nowt
rem No Windows Terminal: a separate window for each server instead
start "Jplanner server" /D "%~dp0Jplanner" cmd /k python server.py 5178
start "GrappleWiki server" /D "%~dp0grapplewiki" cmd /k node server.js
start "Sarivalto server" /D "%~dp0sarivalto" cmd /k python tools\serve.py 8765
:started

rem Give the servers a moment to start before opening the dashboard
timeout /t 3 /nobreak >nul
start "" "%~dp0dashboard.html"
echo.
echo   %GRN%%BOLD%All set.%R% Close a server's tab (or press Ctrl+C in it) to stop it.
echo.
endlocal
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
echo.
echo   %CYN%%BOLD%^> %P%%R%  %DIM%[%BR%]%R%

git -C "%P%" pull --ff-only -q 2>"%TEMP%\start-all-pull.txt"
if not errorlevel 1 goto pulled
set /a COUNT_FAIL+=1
set "FAILED=%FAILED% %P%"
echo     %RED%%BOLD%X FAILED%R%  %RED%git said:%R%
for /f "usebackq delims=" %%e in ("%TEMP%\start-all-pull.txt") do echo       %DIM%%%e%R%
goto dirty

:pulled
for /f %%h in ('git -C "%P%" rev-parse HEAD') do set "NEW=%%h"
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
