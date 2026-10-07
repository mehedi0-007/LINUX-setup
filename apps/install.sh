#!/usr/bin/env bash

set -euo pipefail

CONFIG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APPS_DIR="$CONFIG_DIR/apps"

echo "========================================"
echo " Application Setup"
echo "========================================"

failed=()

# Prints the entries of a list file, skipping blank lines and # comments.
read_list() {
    if [[ -f "$1" ]]; then
        grep -vE '^[[:space:]]*(#|$)' "$1" || true
    fi
}

# Runs one install step. A failure is recorded instead of aborting, so one
# unavailable application does not stop the rest of the setup.
attempt() {
    local name="$1" status
    shift

    echo
    echo "[Apps] $name"

    set +e
    ( set -e; "$@" )
    status=$?
    set -e

    if [[ $status -ne 0 ]]; then
        echo "[Apps] WARNING: $name failed."
        failed+=("$name")
    fi
}

installed() {
    dpkg -s "$1" >/dev/null 2>&1
}

# Downloads a .deb and installs it with its dependencies.
install_deb_url() {
    local url="$1" deb
    deb="$(mktemp --suffix=.deb)"

    curl -fsSL "$url" -o "$deb"
    chmod a+r "$deb"
    sudo apt-get install -y "$deb"
    rm -f "$deb"
}

vendor_brave() {
    installed brave-browser && return 0

    sudo curl -fsSLo /usr/share/keyrings/brave-browser-archive-keyring.gpg \
        https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg
    sudo curl -fsSLo /etc/apt/sources.list.d/brave-browser-release.sources \
        https://brave-browser-apt-release.s3.brave.com/brave-browser.sources

    sudo apt-get update
    sudo apt-get install -y brave-browser
}

vendor_chrome() {
    installed google-chrome-stable && return 0

    # The package adds Google's APT repository itself.
    install_deb_url https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
}

vendor_sublime() {
    installed sublime-text && return 0

    sudo curl -fsSLo /etc/apt/keyrings/sublimehq-pub.asc \
        https://download.sublimetext.com/sublimehq-pub.gpg

    sudo tee /etc/apt/sources.list.d/sublime-text.sources > /dev/null <<EOF
Types: deb
URIs: https://download.sublimetext.com/
Suites: apt/stable/
Signed-By: /etc/apt/keyrings/sublimehq-pub.asc
EOF

    sudo apt-get update
    sudo apt-get install -y sublime-text
}

vendor_anydesk() {
    installed anydesk && return 0

    sudo curl -fsSLo /etc/apt/keyrings/keys.anydesk.com.asc \
        https://keys.anydesk.com/repos/DEB-GPG-KEY

    echo "deb [signed-by=/etc/apt/keyrings/keys.anydesk.com.asc] https://deb.anydesk.com all main" |
        sudo tee /etc/apt/sources.list.d/anydesk-stable.list > /dev/null

    sudo apt-get update
    sudo apt-get install -y anydesk
}

vendor_discord() {
    installed discord && return 0

    install_deb_url "https://discord.com/api/download?platform=linux&format=deb"
}

vendor_antigravity() {
    installed antigravity && return 0

    curl -fsSL https://us-central1-apt.pkg.dev/doc/repo-signing-key.gpg |
        gpg --dearmor |
        sudo tee /etc/apt/keyrings/antigravity-repo-key.gpg > /dev/null

    sudo chmod a+r /etc/apt/keyrings/antigravity-repo-key.gpg

    echo "deb [signed-by=/etc/apt/keyrings/antigravity-repo-key.gpg] https://us-central1-apt.pkg.dev/projects/antigravity-auto-updater-dev/ antigravity-debian main" |
        sudo tee /etc/apt/sources.list.d/antigravity.list > /dev/null

    sudo apt-get update
    sudo apt-get install -y antigravity
}

vendor_winboat() {
    installed winboat && return 0

    local url
    url="$(
        curl -fsSL https://api.github.com/repos/winboat-org/winboat/releases/latest |
        grep -oP '"browser_download_url":\s*"\K[^"]+amd64\.deb' |
        head -n1
    )"

    [[ -n "$url" ]]
    install_deb_url "$url"
}

sudo install -m 0755 -d /etc/apt/keyrings
sudo apt-get update

for package in $(read_list "$APPS_DIR/apt.txt"); do
    attempt "apt: $package" sudo apt-get install -y "$package"
done

for app in $(read_list "$APPS_DIR/vendor.txt"); do
    if declare -F "vendor_$app" >/dev/null; then
        attempt "vendor: $app" "vendor_$app"
    else
        echo "[Apps] WARNING: No installer for '$app' in apps/vendor.txt."
        failed+=("vendor: $app")
    fi
done

for snap in $(read_list "$APPS_DIR/snap.txt"); do
    attempt "snap: $snap" sudo snap install "$snap"
done

if command -v flatpak >/dev/null 2>&1; then
    sudo flatpak remote-add --if-not-exists flathub \
        https://dl.flathub.org/repo/flathub.flatpakrepo

    for ref in $(read_list "$APPS_DIR/flatpak.txt"); do
        attempt "flatpak: $ref" sudo flatpak install -y --noninteractive flathub "$ref"
    done
else
    echo "[Apps] WARNING: flatpak is not installed; skipping apps/flatpak.txt."
    failed+=("flatpak")
fi

echo
if [[ ${#failed[@]} -eq 0 ]]; then
    echo "[Apps] All applications installed."
else
    echo "[Apps] Finished with failures:"
    printf '  - %s\n' "${failed[@]}"
    echo "[Apps] Fix or install these manually, then re-run apps/install.sh."
fi
