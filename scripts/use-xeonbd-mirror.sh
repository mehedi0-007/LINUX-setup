#!/usr/bin/env bash

set -euo pipefail

source_file=/etc/apt/sources.list.d/ubuntu.sources

if [[ ! -f "$source_file" ]]; then
    echo "ERROR: $source_file is missing; cannot switch Ubuntu APT sources safely." >&2
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: Python 3 is required to check and edit Ubuntu APT sources." >&2
    exit 1
fi

. /etc/os-release
codename="${UBUNTU_CODENAME:-}"
if [[ "$ID" != ubuntu || -z "$codename" ]]; then
    echo "ERROR: Could not identify an Ubuntu release codename." >&2
    exit 1
fi

# XeonBD has exposed archives at both paths. Check the actual signed index
# files for this release before choosing a path or modifying APT sources.
mirror="$(python3 - "$codename" <<'PY'
import sys
import urllib.error
import urllib.request

codename = sys.argv[1]
bases = (
    'https://mirror.xeonbd.com/ubuntu-archive/',
    'https://mirror.xeonbd.com/ubuntu-archive/ubuntu/',
    'http://mirror.xeonbd.com/ubuntu-archive/',
    'http://mirror.xeonbd.com/ubuntu-archive/ubuntu/',
)

for base in bases:
    try:
        for suite in (codename, f'{codename}-updates', f'{codename}-security'):
            url = f'{base}dists/{suite}/InRelease'
            with urllib.request.urlopen(url, timeout=10) as response:
                if not response.read(100).startswith(b'-----BEGIN PGP SIGNED MESSAGE-----'):
                    raise ValueError(f'{url} is not a signed APT index')
    except (OSError, ValueError, urllib.error.URLError):
        continue
    print(base)
    break
else:
    sys.exit('ERROR: XeonBD has no reachable signed release, updates, and security indexes for this Ubuntu version.')
PY
)"

echo "[Mirror] Using $mirror"

replacement="$(mktemp)"
trap 'rm -f "$replacement"' EXIT

python3 - "$source_file" "$replacement" "$mirror" "$codename" <<'PY'
import pathlib
import sys
from urllib.parse import urlsplit

source, output, mirror, codename = sys.argv[1:]
original = pathlib.Path(source).read_text()
lines = original.splitlines(keepends=True)
changed = 0
suites = set()

for index, line in enumerate(lines):
    if line.startswith('Suites:'):
        suites.update(line.split(':', 1)[1].split())
    if not line.startswith('URIs:'):
        continue
    uris = line.split(':', 1)[1].split()
    if not uris:
        sys.exit('ERROR: Empty URIs field in ubuntu.sources.')
    for uri in uris:
        parsed = urlsplit(uri)
        host = (parsed.hostname or '').lower()
        if not (host == 'mirror.xeonbd.com' or host == 'archive.ubuntu.com'
                or host == 'security.ubuntu.com' or host.endswith('.archive.ubuntu.com')):
            sys.exit(f'ERROR: Unexpected URI in ubuntu.sources: {uri}')
    lines[index] = f'URIs: {mirror}\n'
    changed += 1

if not changed or not {codename, f'{codename}-security'}.issubset(suites):
    sys.exit('ERROR: ubuntu.sources does not contain the expected Ubuntu release and security suites.')
pathlib.Path(output).write_text(''.join(lines))
PY

if cmp -s "$source_file" "$replacement"; then
    echo "[Mirror] Ubuntu APT sources already use XeonBD."
    sudo apt-get -o APT::Update::Error-Mode=any update
    exit 0
fi

sudo install -d -m 0755 /var/backups/linux-machine-config
backup="$(sudo mktemp /var/backups/linux-machine-config/ubuntu.sources.XXXXXXXX)"
sudo cp -p "$source_file" "$backup"
sudo install -m 0644 "$replacement" "$source_file"

if ! sudo apt-get -o APT::Update::Error-Mode=any update; then
    echo "[Mirror] APT update failed; restoring $source_file from $backup." >&2
    sudo cp -p "$backup" "$source_file"
    exit 1
fi

echo "[Mirror] Ubuntu APT sources switched to XeonBD. Backup: $backup"
