@echo off
setlocal EnableExtensions
REM ============================================================
REM KubeWatch - continuous background traffic (keeps the graphs alive)
REM Every 5s: 20 normal requests, and 1 error every 4th round (~1% errors).
REM Requires port-forward on :8080. Press Ctrl+C to stop.
REM ============================================================
set "APP=http://localhost:8080"
curl -s -o nul -w "%%{http_code}" "%APP%/api/health" | findstr "200" >nul || (
    echo Application not reachable on %APP%. Run scripts\port-forward.bat first.
    exit /b 1
)
echo Generating traffic against %APP% (Ctrl+C to stop)...
set /a ROUND=0
:loop
set /a ROUND+=1
curl -s -o nul -X POST "%APP%/api/traffic?count=20&kind=ok"
set /a MOD=ROUND %% 4
if %MOD%==0 curl -s -o nul -X POST "%APP%/api/traffic?count=1&kind=error"
echo   round %ROUND% sent
timeout /t 5 /nobreak >nul
goto :loop
