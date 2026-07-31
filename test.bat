@echo off
set PID_FILE=Z:\C. Alternate\Input-overlay\input-overlay.pid
set PID=
if exist "%PID_FILE%" call :readPid
echo PID=[%PID%]
goto :eof
:readPid
set /p PID=<"%PID_FILE%"
goto :eof
