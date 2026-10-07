#!/usr/bin/env bash

set -euo pipefail

CONFIG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXT_SOURCE="$CONFIG_DIR/assets/gnome-extensions"
EXT_TARGET="$HOME/.local/share/gnome-shell/extensions"

echo "[Extensions] Installing user extensions..."

mkdir -p "$EXT_TARGET"

extensions=(
    "blur-my-shell@aunetx"
    "dash-to-dock@micxgx.gmail.com"
    "user-theme@gnome-shell-extensions.gcampax.github.com"
    "compiz-alike-magic-lamp-effect@hermes83.github.com"
    "Vitals@CoreCoding.com"
    "compiz-windows-effect@hermes83.github.com"
    "ddcbrightness@lucaso.io"
)

# Enabled on the reference machine but not bundled; fetched on a best-effort basis.
remote_extensions=(
    "lockscreen-studio@pedro.projects"
    "gnome-ddc-brightness-contrast@leoleguizamon97.github.io"
)

for ext in "${extensions[@]}"; do

    source="$EXT_SOURCE/$ext"
    target="$EXT_TARGET/$ext"

    if [[ ! -d "$source" ]]; then
        echo "[Extensions] ERROR: Missing $ext"
        exit 1
    fi

    echo "[Extensions] Installing $ext"

    rm -rf "$target"
    cp -a "$source" "$target"

done

echo "[Extensions] Compiling extension schemas..."

for ext in "${extensions[@]}"; do
    schema_dir="$EXT_TARGET/$ext/schemas"

    if [[ -d "$schema_dir" ]]; then
        glib-compile-schemas "$schema_dir"
    fi
done

echo "[Extensions] Installing extensions from extensions.gnome.org..."

shell_major="$(gnome-shell --version | grep -oE '[0-9]+' | head -n1)"

for ext in "${remote_extensions[@]}"; do

    if [[ -d "$EXT_TARGET/$ext" ]]; then
        echo "[Extensions] Already installed: $ext"
        continue
    fi

    bundle="$(mktemp --suffix=.zip)"

    download_path="$(
        curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=${ext}&shell_version=${shell_major}" |
        grep -oP '"download_url":\s*"\K[^"]+' || true
    )"

    if [[ -n "$download_path" ]] &&
        curl -fsSL "https://extensions.gnome.org${download_path}" -o "$bundle" &&
        gnome-extensions install --force "$bundle"; then
        echo "[Extensions] Installed $ext"
    else
        echo "[Extensions] WARNING: Could not install $ext; add it from Extension Manager."
    fi

    rm -f "$bundle"

done

echo "[Extensions] Enabling extensions..."

# Appends a value to a gsettings string-array key unless it is already there.
add_to_list() {
    local key="$1" value="$2" current

    current="$(gsettings get org.gnome.shell "$key")"

    if [[ "$current" == *"'$value'"* ]]; then
        return
    fi

    if [[ "$current" == "@as []" || "$current" == "[]" ]]; then
        gsettings set org.gnome.shell "$key" "['$value']"
    else
        gsettings set org.gnome.shell "$key" "${current%]}, '$value']"
    fi
}

# The running shell only discovers newly copied extensions at the next login,
# so `gnome-extensions enable` fails here. Write the enabled list directly.
for ext in "${extensions[@]}" "${remote_extensions[@]}"; do
    if [[ -d "$EXT_TARGET/$ext" ]]; then
        add_to_list enabled-extensions "$ext"
    fi
done

# Ubuntu Dock is a Dash-to-Dock fork; running both gives two docks.
add_to_list disabled-extensions "ubuntu-dock@ubuntu.com"

gsettings set org.gnome.shell disable-user-extensions false

echo "[Extensions] Restoring extension settings..."

declare -A dconf_paths=(
    ["blur-my-shell@aunetx"]="/org/gnome/shell/extensions/blur-my-shell/"
    ["dash-to-dock@micxgx.gmail.com"]="/org/gnome/shell/extensions/dash-to-dock/"
    ["user-theme@gnome-shell-extensions.gcampax.github.com"]="/org/gnome/shell/extensions/user-theme/"
    ["compiz-alike-magic-lamp-effect@hermes83.github.com"]="/org/gnome/shell/extensions/ncom/github/hermes83/compiz-alike-magic-lamp-effect/"
    ["Vitals@CoreCoding.com"]="/org/gnome/shell/extensions/vitals/"
    ["compiz-windows-effect@hermes83.github.com"]="/org/gnome/shell/extensions/com/github/hermes83/compiz-windows-effect/"
    ["ddcbrightness@lucaso.io"]="/org/gnome/shell/extensions/ddcbrightness/"
    ["lockscreen-studio@pedro.projects"]="/org/gnome/shell/extensions/lockscreen-studio/"
)

for ext in "${extensions[@]}" "${remote_extensions[@]}"; do

    config="$CONFIG_DIR/config/extensions/$ext.dconf"
    path="${dconf_paths[$ext]:-}"

    if [[ -n "$path" && -f "$config" && -s "$config" ]]; then
        echo "[Extensions] Restoring $ext settings"
        dconf load "$path" < "$config"
    fi

done

echo "[Extensions] Done."
