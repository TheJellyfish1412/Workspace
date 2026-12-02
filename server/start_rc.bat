@echo off
rem Remote console server on this PC (port 8767), in its own minimized window; close that window to stop it.
rem The game connects with the "Remote Console" toggle (System > Connection) of template/Template_v4.lua;
rem set "Server URL" there to http://<this PC's LAN IP>:8767.
rem Then, from this folder:  python rc.py run -e "Log(game.JobId)"   /   python rc.py run file.lua   /   python rc.py clients
setlocal
cd /d "%~dp0"

netstat -ano | findstr /r /c:":8767 .*LISTENING" >nul
if not errorlevel 1 (
    echo  Port 8767 is in use already - a remote console runs.
) else (
    start "Remote console (8767)" /min python rc.py serve
    echo  started: remote console on 8767
)
timeout /t 2 /nobreak >nul
echo.
powershell -NoProfile -Command "try { $c = Invoke-RestMethod -TimeoutSec 3 http://127.0.0.1:8767/rc/clients; 'console: up, clients ' + @($c).Count } catch { 'console: no answer yet' }"
echo.
echo  This PC's addresses (use one in the game's Server URL):
powershell -NoProfile -Command "Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | ForEach-Object { '   http://' + $_.IPAddress + ':8767' }"
pause
