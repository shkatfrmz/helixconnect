@echo off
setlocal
cd /d "%~dp0"

where node >nul 2>nul
if errorlevel 1 goto INSTALL_NODE
goto CHECK_NPM

:INSTALL_NODE
echo Node.js 18+ not found. Attempting to install it...
where winget >nul 2>nul
if errorlevel 1 (
  echo winget isn't available on this system, so Node.js can't be installed automatically.
  echo Install it from https://nodejs.org then run this script again.
  exit /b 1
)
winget install -e --id OpenJS.NodeJS.LTS --silent --accept-package-agreements --accept-source-agreements
call :refresh_path
where node >nul 2>nul
if errorlevel 1 (
  echo Node.js was installed, but this window's PATH hasn't picked it up yet.
  echo Close this window, open a new terminal, and run start.bat again.
  exit /b 1
)

:CHECK_NPM
where npm >nul 2>nul
if errorlevel 1 (
  echo npm is required. It ships with Node.js.
  exit /b 1
)

if not exist node_modules goto INSTALL_DEPS
if not exist backend\node_modules goto INSTALL_DEPS
if not exist frontend\node_modules goto INSTALL_DEPS
goto RELAY

:INSTALL_DEPS
echo Installing Helix...
call npm install
if errorlevel 1 exit /b 1

:RELAY
where docker >nul 2>nul
if errorlevel 1 goto INSTALL_DOCKER
goto COMPOSE

:INSTALL_DOCKER
echo Docker not found. Attempting to install it...
where winget >nul 2>nul
if errorlevel 1 (
  echo winget isn't available on this system, so Docker can't be installed automatically.
  echo Helix will open in preview mode. Install Docker Desktop from
  echo https://www.docker.com/products/docker-desktop/ for live RDP/VNC/SSH.
  goto RUN
)
winget install -e --id Docker.DockerDesktop --silent --accept-package-agreements --accept-source-agreements
echo Docker Desktop installed. It needs to be started manually at least once
echo ^(it may also ask to enable WSL2 and require a reboot^) before live
echo RDP/VNC/SSH will work. Helix will open in preview mode for now.
goto RUN

:COMPOSE
docker compose version >nul 2>nul
if not errorlevel 1 (
  echo Starting display relay...
  docker compose up -d guacd
  if errorlevel 1 echo Could not reach the Docker daemon. Helix will open in preview mode.
  goto RUN
)

where docker-compose >nul 2>nul
if not errorlevel 1 (
  echo Starting display relay...
  docker-compose up -d guacd
  if errorlevel 1 echo Could not reach the Docker daemon. Helix will open in preview mode.
  goto RUN
)

echo Docker is installed but Compose is missing. Helix will open in preview mode.

:RUN
if "%GUACD_HOST%"=="" set GUACD_HOST=127.0.0.1
if "%GUACD_PORT%"=="" set GUACD_PORT=4822

echo.
echo Helix Remote  http://localhost:5173
echo Sign in       admin / admin
echo Stop          Ctrl+C
echo.

call npm run dev
goto :EOF

:refresh_path
rem winget installers update the machine/user PATH in the registry, but this
rem cmd.exe session doesn't see it without re-reading it from both hives.
for /f "tokens=2,*" %%A in ('reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" /v Path 2^>nul') do set "SYS_PATH=%%B"
for /f "tokens=2,*" %%A in ('reg query "HKCU\Environment" /v Path 2^>nul') do set "USER_PATH=%%B"
set "PATH=%SYS_PATH%;%USER_PATH%"
goto :EOF
