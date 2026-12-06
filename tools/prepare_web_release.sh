#!/usr/bin/env bash
# Prepare the current commit in a checked-out gh-pages branch.
set -euo pipefail
pages=$(cd "${1:?Pass the gh-pages checkout path}" && pwd)
[[ $(git -C "$pages" branch --show-current) == gh-pages ]]
repo=$(git rev-parse --show-toplevel)
revision=$(git -C "$repo" rev-parse --short HEAD)
releases="$pages/releases"
mkdir -p "$releases"
shopt -s nullglob
patch=0
for release in "$releases"/0.0.*-*; do
    name=$(basename "$release")
    if [[ $name =~ ^0\.0\.([0-9]+)-([[:xdigit:]]+)$ ]]; then
        if [[ ${BASH_REMATCH[2]} == "$revision" ]]; then
            echo "https://han9067.github.io/FantasyRPG1/releases/$name/?v=${name%-*}"
            exit 0
        fi
        number=${BASH_REMATCH[1]}
        if (( number >= patch )); then patch=$((number + 1)); fi
    fi
done
version="0.0.$patch"
name="$version-$revision"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/project" "$stage/web"
git -C "$repo" archive HEAD | tar -x -C "$stage/project"
sed -i "s/^config\/version=.*/config\/version=\"$version\"/" "$stage/project/project.godot"
godot --headless --path "$stage/project" --editor --import
godot --headless --path "$stage/project" --export-release Web "$stage/web/index.html"
python3 - "$stage/web/index.html" "$stage/index.html" "$name" <<'PY'
from pathlib import Path
import sys
source, target, release = sys.argv[1:]
html = Path(source).read_text()
if html.count('<head>') != 1:
    raise ValueError("Godot HTML template needs one head element")
Path(target).write_text(html.replace('<head>', f'<head>\n\t\t<base href="./releases/{release}/">'))
PY
mv "$stage/web" "$releases/$name"
cp "$stage/index.html" "$pages/index.html"
echo "https://han9067.github.io/FantasyRPG1/releases/$name/?v=$version"
