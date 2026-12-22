#!/usr/bin/env bash
# Build a deterministic Windows ZIP from the current Git commit.
set -euo pipefail

version=${1:?Usage: tools/package-windows.sh VERSION GTK_PREFIX}
gtk_prefix=${2:?Usage: tools/package-windows.sh VERSION GTK_PREFIX}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
    echo "Expected a version like 0.3.0" >&2
    exit 1
}

zig_bin=${ZIG:-zig}
[[ $("$zig_bin" version) == 0.16.0 ]] || {
    echo "This package requires Zig 0.16.0" >&2
    exit 1
}
strip_bin=${STRIP:-strip}
command -v "$strip_bin" >/dev/null || {
    echo "The package requires a PE-aware strip utility (set STRIP=...)" >&2
    exit 1
}
gtk_prefix=$(cd "$gtk_prefix" && pwd)
[[ -f "$gtk_prefix/lib/libgtk-3.dll.a" ]] || {
    echo "GTK prefix does not contain MinGW GTK import libraries: $gtk_prefix" >&2
    exit 1
}
compgen -G "$gtk_prefix/bin/*.dll" >/dev/null || {
    echo "GTK prefix does not contain runtime DLLs: $gtk_prefix/bin" >&2
    exit 1
}

cd "$(dirname "$0")/.."
commit=$(git rev-parse HEAD)
timestamp=$(git show -s --format=%ct "$commit")
name="stick-man-$version-windows-x86_64"
release_dir="$PWD/dist/$version"
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/source" "$release_dir"

git archive "$commit" | tar -xf - -C "$stage/source"
cd "$stage/source"
"$zig_bin" build -Dtarget=x86_64-windows-gnu -Dgtk-prefix="$gtk_prefix" -Doptimize=ReleaseSafe

tree="$stage/$name"
mkdir -p "$tree/share"
"$strip_bin" -o "$tree/stick-man.exe" zig-out/bin/stick-man.exe
chmod 755 "$tree/stick-man.exe"
cp "$gtk_prefix"/bin/*.dll "$tree/"
for sharedir in gtk-3.0 icons mime glib-2.0 fontconfig; do
    if [[ -d "$gtk_prefix/share/$sharedir" ]]; then
        cp -R "$gtk_prefix/share/$sharedir" "$tree/share/"
    fi
done
cp -R README.md LICENSE assets examples licenses "$tree/"
mkdir "$tree/tools" "$tree/vendor" "$tree/vendor/scoundrill-geometry"
cp tools/stick-man-mcp.py "$tree/tools/"
cp vendor/scoundrill-geometry/LICENSE "$tree/vendor/scoundrill-geometry/"

cat > "$tree/START HERE - Windows.txt" <<NOTES
Stick Man $version for Windows x86-64

Built from commit $commit with Zig 0.16.0 and the MSYS2 MinGW GTK 3 runtime.
Run stick-man.exe. The included DLLs and GTK data files must remain beside it.
See README.md for command-line and MCP usage.
NOTES

SOURCE_DATE_EPOCH="$timestamp" python3 - "$tree" "$stage/$name.zip" <<'PY'
import os
import sys
import time
import zipfile

source, destination = sys.argv[1:3]
epoch = int(os.environ["SOURCE_DATE_EPOCH"])
date_time = time.gmtime(max(epoch, 315532800))[:6]

with zipfile.ZipFile(destination, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
    for root, directories, files in os.walk(source):
        directories.sort()
        for filename in sorted(files):
            path = os.path.join(root, filename)
            name = os.path.relpath(path, os.path.dirname(source)).replace(os.sep, "/")
            info = zipfile.ZipInfo(name, date_time)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.create_system = 0
            info.external_attr = 0
            with open(path, "rb") as handle:
                archive.writestr(info, handle.read())
PY

cd "$stage"
sha256sum "$name.zip" > SHA256SUMS-windows
mv "$name.zip" SHA256SUMS-windows "$release_dir/"
echo "Package written to $release_dir/$name.zip"
