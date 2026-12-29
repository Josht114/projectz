@echo off
rem Pull the latest changes from GitHub for every project in this folder, then start the web servers.
rem Opens one Windows Terminal window called "servers": an "Updates" tab with a colourful summary of
rem what each pull brought in (from laptop-update-all.bat), then a tab for each server (run through
rem laptop-run-server.bat, so laptop-update-all.bat can restart them later). Finally opens laptop-dashboard.html.
cd /d "%~dp0"

if /i "%~1"=="--run" goto run
where wt.exe >nul 2>nul
if errorlevel 1 goto run
rem Re-run this script inside a Windows Terminal tab so the summary shows there, in colour
wt -w servers nt --title "Updates" --suppressApplicationTitle -d "%~dp0." cmd /k "%~f0" --run
exit /b

:run
call "%~dp0laptop-update-all.bat" --pull-only

setlocal
for /f %%a in ('echo prompt $E ^| cmd') do set "ESC=%%a"
set "R=%ESC%[0m"
set "BOLD=%ESC%[1m"
set "GRN=%ESC%[92m"
set "BLU=%ESC%[94m"

echo.
echo   %BOLD%Starting servers%R%
echo     %BLU%Jplanner   %R%  http://localhost:5178
echo     %BLU%GrappleWiki%R%  http://localhost:8417
echo     %BLU%Sarivalto  %R%  http://localhost:8765

where wt.exe >nul 2>nul
if errorlevel 1 goto nowt
rem A tab for each server, in the same "servers" window
wt -w servers nt --title "Jplanner" --suppressApplicationTitle -d "%~dp0." cmd /k "%~dp0laptop-run-server.bat" Jplanner ; nt --title "GrappleWiki" --suppressApplicationTitle -d "%~dp0." cmd /k "%~dp0laptop-run-server.bat" GrappleWiki ; nt --title "Sarivalto" --suppressApplicationTitle -d "%~dp0." cmd /k "%~dp0laptop-run-server.bat" Sarivalto
goto started
:nowt
rem No Windows Terminal: a separate window for each server instead
start "Jplanner server" cmd /k "%~dp0laptop-run-server.bat" Jplanner
start "GrappleWiki server" cmd /k "%~dp0laptop-run-server.bat" GrappleWiki
start "Sarivalto server" cmd /k "%~dp0laptop-run-server.bat" Sarivalto
:started

rem Give the servers a moment to start before opening the dashboard
timeout /t 3 /nobreak >nul
start "" "%~dp0laptop-dashboard.html"
echo.
echo   %GRN%%BOLD%All set.%R% Close a server's tab (or press Ctrl+C in it) to stop it.
echo   Run laptop-update-all.bat any time to pull new changes and restart servers that need it.
echo.
endlocal
exit /b
