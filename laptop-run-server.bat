@echo off
rem Run one project's server:  laptop-run-server.bat Jplanner | GrappleWiki | Sarivalto
rem laptop-update-all.bat restarts it with the latest code by leaving a flag file and stopping the server;
rem this loop then starts it again in the same tab. Ctrl+C stops it for good.
setlocal
for /f %%a in ('echo prompt $E ^| cmd') do set "ESC=%%a"
set "R=%ESC%[0m"
set "BOLD=%ESC%[1m"
set "DIM=%ESC%[90m"
set "GRN=%ESC%[92m"
set "YEL=%ESC%[93m"
set "CYN=%ESC%[96m"
set "RED=%ESC%[91m"

set "NAME=%~1"
set "DIR="
if /i "%NAME%"=="Jplanner"    (set "DIR=Jplanner"    & set "RUN=python server.py 5178"         & set "URL=http://localhost:5178")
if /i "%NAME%"=="GrappleWiki" (set "DIR=grapplewiki" & set "RUN=node server.js"                & set "URL=http://localhost:8417")
if /i "%NAME%"=="Sarivalto"   (set "DIR=sarivalto"   & set "RUN=python tools\serve.py 8765"    & set "URL=http://localhost:8765")
if not defined DIR (
  echo %RED%Unknown server "%NAME%". Use Jplanner, GrappleWiki or Sarivalto.%R%
  exit /b 1
)

set "FLAG=%TEMP%\projects-restart-%NAME%.flag"
del "%FLAG%" >nul 2>nul
cd /d "%~dp0%DIR%"

:loop
echo.
echo   %CYN%%BOLD%^> %NAME%%R%  %GRN%%URL%%R%  %DIM%(Ctrl+C to stop)%R%
echo.
%RUN%
if not exist "%FLAG%" goto stopped
del "%FLAG%" >nul 2>nul
echo.
echo   %YEL%%BOLD%Restarting %NAME% with the latest code...%R%
goto loop

:stopped
echo.
echo   %DIM%%NAME% server stopped.%R%
endlocal
