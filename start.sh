#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")" || exit 1

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
  fi
fi

node_version_ok() {
  command -v node >/dev/null 2>&1 || return 1
  local major
  major="$(node -v | sed 's/^v//' | cut -d. -f1)"
  [ "$major" -ge 18 ] 2>/dev/null
}

install_node() {
  echo "Node.js 18+ not found. Attempting to install it..."
  local os
  os="$(uname -s)"
  if [ "$os" = "Darwin" ]; then
    if command -v brew >/dev/null 2>&1; then
      brew install node
    else
      echo "Homebrew isn't installed, so Node.js can't be installed automatically on macOS."
      echo "Install Homebrew (https://brew.sh) or Node.js directly (https://nodejs.org), then run this script again."
      return 1
    fi
  elif [ "$os" = "Linux" ] && [ -r /etc/os-release ]; then
    . /etc/os-release
    case "${ID:-}${ID_LIKE:-}" in
      *debian*|*ubuntu*)
        curl -fsSL https://deb.nodesource.com/setup_20.x | $SUDO -E bash - \
          && $SUDO apt-get install -y nodejs
        ;;
      *fedora*|*rhel*|*centos*)
        curl -fsSL https://rpm.nodesource.com/setup_20.x | $SUDO -E bash - \
          && { $SUDO dnf install -y nodejs 2>/dev/null || $SUDO yum install -y nodejs; }
        ;;
      *alpine*)
        $SUDO apk add --update nodejs npm
        ;;
      *arch*)
        $SUDO pacman -Sy --noconfirm nodejs npm
        ;;
      *)
        echo "Unrecognized Linux distribution (${ID:-unknown}); can't auto-install Node.js."
        echo "Install Node.js 18+ yourself (https://nodejs.org) then run this script again."
        return 1
        ;;
    esac
  else
    echo "Can't auto-install Node.js on this system."
    echo "Install Node.js 18+ from https://nodejs.org then run this script again."
    return 1
  fi
}

install_docker() {
  echo "Docker not found. Attempting to install it..."
  local os
  os="$(uname -s)"
  if [ "$os" = "Linux" ]; then
    if curl -fsSL https://get.docker.com | $SUDO sh; then
      $SUDO systemctl enable --now docker >/dev/null 2>&1 \
        || $SUDO service docker start >/dev/null 2>&1 \
        || true
      if [ -n "$SUDO" ]; then
        $SUDO usermod -aG docker "$(id -un)" >/dev/null 2>&1 || true
        echo "Docker installed. You've been added to the 'docker' group — log out and back in"
        echo "(or run 'newgrp docker') so future runs don't need sudo. Using sudo for this run."
        DOCKER_SUDO="$SUDO"
      fi
      return 0
    else
      echo "Docker's install script failed. Install Docker manually (https://docs.docker.com/engine/install/)."
      return 1
    fi
  elif [ "$os" = "Darwin" ]; then
    if command -v brew >/dev/null 2>&1; then
      brew install --cask docker
      echo "Docker Desktop installed. Open it once from Applications to finish setup"
      echo "(it needs to install a privileged helper and start its VM), then re-run this script."
      return 1
    else
      echo "Homebrew isn't installed, so Docker Desktop can't be installed automatically on macOS."
      echo "Install it from https://www.docker.com/products/docker-desktop/, then run this script again."
      return 1
    fi
  else
    echo "Can't auto-install Docker on this system."
    echo "Install it from https://docs.docker.com/get-started/get-docker/ then run this script again."
    return 1
  fi
}

if ! node_version_ok; then
  if ! install_node; then
    exit 1
  fi
  if ! node_version_ok; then
    echo "Node.js install did not complete successfully."
    echo "Install Node.js 18+ manually from https://nodejs.org then run this script again."
    exit 1
  fi
fi

if ! command -v npm >/dev/null 2>&1; then
  echo "npm is required (it ships with Node.js) but wasn't found even after installing Node.js."
  exit 1
fi

if [ ! -d node_modules ] || [ ! -d backend/node_modules ] || [ ! -d frontend/node_modules ]; then
  echo "Installing Helix…"
  npm install
fi

DOCKER_SUDO=""
if ! command -v docker >/dev/null 2>&1; then
  install_docker || true
fi

if command -v docker >/dev/null 2>&1; then
  DOCKER_CMD="${DOCKER_SUDO} docker"
  if $DOCKER_CMD compose version >/dev/null 2>&1; then
    echo "Starting display relay…"
    # The Docker CLI can be present with no daemon running (Docker Desktop
    # not started, no permission on the socket, etc). Don't let that abort
    # the whole script — fall back to preview mode instead.
    if ! $DOCKER_CMD compose up -d guacd; then
      echo "Could not reach the Docker daemon. Helix will open in preview mode (catalog works, live desktops need Docker running)."
    fi
  elif command -v docker-compose >/dev/null 2>&1; then
    echo "Starting display relay…"
    if ! ${DOCKER_SUDO} docker-compose up -d guacd; then
      echo "Could not reach the Docker daemon. Helix will open in preview mode (catalog works, live desktops need Docker running)."
    fi
  else
    echo "Docker is installed but Compose is missing. Helix will open in preview mode."
  fi
else
  echo "Docker isn't available. Helix will open in preview mode (catalog works, live desktops need Docker)."
fi

export GUACD_HOST="${GUACD_HOST:-127.0.0.1}"
export GUACD_PORT="${GUACD_PORT:-4822}"

echo
echo "Helix Remote  http://localhost:5173"
echo "Sign in       admin / admin"
echo "Stop          Ctrl+C"
echo

npm run dev
