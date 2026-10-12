#!/usr/bin/env bash

set -euo pipefail

CONFIG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "========================================"
echo " Linux Machine Configuration"
echo "========================================"

if [[ ! -f /etc/os-release ]]; then
    echo "ERROR: Cannot determine operating system."
    exit 1
fi

source /etc/os-release

if [[ "$ID" != "ubuntu" ]]; then
    echo "ERROR: This configuration is intended for Ubuntu."
    exit 1
fi

echo
echo "Detected: $PRETTY_NAME"

# The bundled GNOME extensions only support the GNOME Shell shipped with 26.04.
if [[ "${VERSION_ID:-}" != "26.04" && "${ALLOW_UNSUPPORTED:-0}" != "1" ]]; then
    echo "ERROR: This configuration targets Ubuntu 26.04 (found ${VERSION_ID:-unknown})."
    echo "       Re-run with ALLOW_UNSUPPORTED=1 to continue anyway."
    exit 1
fi

# Everything is installed into the invoking user's home; sudo is used only where needed.
if [[ "$EUID" -eq 0 ]]; then
    echo "ERROR: Run this as your normal user, not as root or with sudo."
    exit 1
fi

if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    echo "ERROR: No desktop session found. Run this from a terminal inside GNOME."
    exit 1
fi

echo
echo "[0/6] Configuring XeonBD Ubuntu mirror..."
bash "$CONFIG_DIR/scripts/use-xeonbd-mirror.sh"

echo
echo "[1/6] Desktop packages..."
"$CONFIG_DIR/desktop/install.sh"

echo
echo "[2/6] Desktop configuration..."
"$CONFIG_DIR/desktop/configure.sh"

echo
echo "[3/6] Development environment..."
"$CONFIG_DIR/development/install.sh"

echo
echo "[4/6] Shell environment..."
"$CONFIG_DIR/shell/install.sh"

echo
echo "[5/6] Git configuration..."
"$CONFIG_DIR/git/configure.sh"

echo
echo "[6/6] Applications..."
if [[ "${SKIP_APPS:-0}" == "1" ]]; then
    echo "Skipped (SKIP_APPS=1)."
else
    bash "$CONFIG_DIR/apps/install.sh"
fi

echo
echo "========================================"
echo " Machine configuration complete"
echo "========================================"
echo
echo "Log out and back in to load the GNOME extensions and Docker group."
