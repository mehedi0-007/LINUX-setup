#!/usr/bin/env bash

set -euo pipefail

echo "========================================"
echo " VS Code Setup"
echo "========================================"

if command -v code >/dev/null 2>&1; then
    echo "[VS Code] Already installed:"
    code --version | head -n1 || true
    exit 0
fi

echo "[VS Code] Installing Microsoft repository..."

sudo apt update
sudo apt install -y wget gpg apt-transport-https

# Same key path and source file the `code` package manages itself; a second
# entry with a different Signed-By makes every later `apt update` fail.
wget -qO- https://packages.microsoft.com/keys/microsoft.asc \
    | gpg --dearmor \
    | sudo tee /usr/share/keyrings/microsoft.gpg > /dev/null

sudo chmod a+r /usr/share/keyrings/microsoft.gpg

sudo rm -f /etc/apt/sources.list.d/vscode.list

sudo tee /etc/apt/sources.list.d/vscode.sources > /dev/null <<EOF
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: $(dpkg --print-architecture)
Signed-By: /usr/share/keyrings/microsoft.gpg
EOF

sudo apt update
sudo apt install -y code

echo
echo "[VS Code] Installed:"
code --version | head -n1 || true

echo
echo "[VS Code] Setup complete."
