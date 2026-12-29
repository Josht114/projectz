@echo off
rem Commit every change in every project in this folder and push it to GitHub, with a colourful report.
rem Asks for a commit message (blank uses a default), or take one as an argument:  laptop-commit-all.bat "Tidy up"
cd /d "%~dp0"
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

echo.
echo   %MAG%%BOLD%=====================================================%R%
echo   %CYN%%BOLD%      COMMITTING AND PUSHING EVERY PROJECT%R%
echo   %MAG%%BOLD%=====================================================%R%
echo.

set "MSG=%~1"
if not defined MSG set /p "MSG=  %BOLD%Commit message%R% %DIM%(leave blank for a default)%R%: "
if not defined MSG set "MSG=Update from %COMPUTERNAME%, %date% %time:~0,5%"
rem Write the message to a file so quotes, & and other symbols in it can't break anything
set "MSGFILE=%TEMP%\commit-all-msg.txt"
setlocal EnableDelayedExpansion
> "%MSGFILE%" echo(!MSG!
endlocal

set "COUNT_COMMIT=0"
set "COUNT_PUSH=0"
set "COUNT_CLEAN=0"
set "COUNT_FAIL=0"
set "FAILED="
set "LOCALONLY="

for /d %%D in (*) do if exist "%%D\.git" call :dorepo "%%D"

echo.
echo   %MAG%%BOLD%-----------------------------------------------------%R%
echo   %BOLD%Summary:%R%  %YEL%%COUNT_COMMIT% committed%R%  %DIM%/%R%  %BLU%%COUNT_PUSH% pushed%R%  %DIM%/%R%  %GRN%%COUNT_CLEAN% nothing to do%R%  %DIM%/%R%  %RED%%COUNT_FAIL% failed%R%
if defined FAILED echo   %RED%Needs a look:%FAILED%%R%
if defined LOCALONLY echo   %YEL%Committed here only, no GitHub branch to push to:%LOCALONLY%%R%
echo   %MAG%%BOLD%-----------------------------------------------------%R%
echo.
set "DONEMSG=%GRN%%BOLD%All done.%R% Everything is on GitHub."
if defined LOCALONLY set "DONEMSG=%GRN%%BOLD%All done.%R% Everything with a GitHub branch is on GitHub."
if not "%COUNT_FAIL%"=="0" set "DONEMSG=%RED%%BOLD%Done, with problems.%R% See the red messages above."
echo   %DONEMSG%
echo.
del "%MSGFILE%" >nul 2>nul
endlocal
pause
exit /b


rem ---- Commit and push one project ----------------------------------------
:dorepo
set "P=%~1"
set "BR="
set "UP="
set "CH=0"
set "AHEAD=0"
set "DIDCOMMIT="
for /f %%b in ('git -C "%P%" branch --show-current 2^>nul') do set "BR=%%b"
echo.
echo   %CYN%%BOLD%^> %P%%R%  %DIM%[%BR%]%R%

rem 1. Commit anything that has changed
for /f %%c in ('git -C "%P%" status --porcelain ^| find /c /v ""') do set "CH=%%c"
if "%CH%"=="0" goto push
echo     %YEL%%BOLD%%CH% changed file^(s^):%R%
for /f "tokens=1* delims=:" %%a in ('git -C "%P%" -c color.status^=always status --short ^| findstr /n "^"') do if %%a leq 15 echo       %%b
if %CH% gtr 15 echo       %DIM%...and more%R%
git -C "%P%" add -A 2>nul
git -C "%P%" commit -q -F "%MSGFILE%" >"%TEMP%\commit-all-out.txt" 2>&1
if errorlevel 1 goto commitfail
set "DIDCOMMIT=1"
set /a COUNT_COMMIT+=1
echo     %GRN%%BOLD%COMMITTED%R%
git -C "%P%" --no-pager log -1 --color=always --pretty=format:"      %%C(yellow)%%h%%C(reset)  %%s"
echo.
for /f "delims=" %%s in ('git -C "%P%" --no-pager show --shortstat --format^= HEAD') do echo      %DIM%%%s%R%

:push
rem 2. Push any commits GitHub doesn't have yet
for /f %%u in ('git -C "%P%" rev-parse --abbrev-ref @{u} 2^>nul') do set "UP=%%u"
if not defined UP goto noupstream
for /f %%n in ('git -C "%P%" rev-list --count @{u}..HEAD') do set "AHEAD=%%n"
if "%AHEAD%"=="0" goto clean
git -C "%P%" push -q >"%TEMP%\commit-all-out.txt" 2>&1
if not errorlevel 1 goto pushed
rem GitHub has commits we don't: bring them in first, then try again
echo     %YEL%GitHub has newer commits, pulling them in first...%R%
git -C "%P%" pull --rebase -q >"%TEMP%\commit-all-out.txt" 2>&1
if errorlevel 1 goto rebasefail
git -C "%P%" push -q >"%TEMP%\commit-all-out.txt" 2>&1
if errorlevel 1 goto pushfail
:pushed
set /a COUNT_PUSH+=1
echo     %BLU%%BOLD%PUSHED%R%  %BLU%%AHEAD% commit^(s^) to %UP%%R%
exit /b

:clean
if defined DIDCOMMIT exit /b
set /a COUNT_CLEAN+=1
echo     %GRN%%BOLD%OK%R%  %GRN%nothing to commit, GitHub is up to date%R%
exit /b

:noupstream
if not defined DIDCOMMIT (set /a COUNT_CLEAN+=1 & echo     %GRN%%BOLD%OK%R%  %GRN%nothing to commit%R% %DIM%- not linked to GitHub%R%& exit /b)
set "LOCALONLY=%LOCALONLY% %P%"
echo     %YEL%%BOLD%NOT PUSHED%R%  %YEL%this branch isn't linked to GitHub, so the commit stays on this computer%R%
exit /b

:commitfail
set /a COUNT_FAIL+=1
set "FAILED=%FAILED% %P%"
echo     %RED%%BOLD%X COMMIT FAILED%R%  %RED%git said:%R%
goto showerr

:rebasefail
git -C "%P%" rebase --abort >nul 2>nul
set /a COUNT_FAIL+=1
set "FAILED=%FAILED% %P%"
echo     %RED%%BOLD%X PUSH FAILED%R%  %RED%your changes clash with GitHub's. Your commit is safe here; sort the clash out with git. git said:%R%
goto showerr

:pushfail
set /a COUNT_FAIL+=1
set "FAILED=%FAILED% %P%"
echo     %RED%%BOLD%X PUSH FAILED%R%  %RED%git said:%R%

:showerr
for /f "usebackq delims=" %%e in ("%TEMP%\commit-all-out.txt") do echo       %DIM%%%e%R%
exit /b
