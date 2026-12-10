#!/usr/bin/env bash
# Build and stage the latest game in a checked-out gh-pages branch.
set -euo pipefail
pages=$(cd "${1:?Pass the gh-pages checkout path}" && pwd)
[[ $(git -C "$pages" branch --show-current) == gh-pages ]]
repo=$(git rev-parse --show-toplevel)
revision=$(git -C "$repo" rev-parse --short HEAD)
# Serialize the version calculation and replacement within this checkout.
exec 9>"$(git -C "$pages" rev-parse --absolute-git-dir)/prepare-web-release.lock"
flock 9

releases="$pages/releases"
mkdir -p "$releases"
shopt -s nullglob
previous=()
latest=-1
current=""
for release in "$releases"/0.0.*-*; do
    name=${release##*/}
    if [[ -d $release && $name =~ ^0\.0\.([0-9]+)-([[:xdigit:]]+)$ ]]; then
        number=$((10#${BASH_REMATCH[1]}))
        previous+=("$release")
        if (( number > latest )); then
            latest=$number
            current=$name
        fi
    fi
done

stage=$(mktemp -d "$pages/.prepare-web.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
if [[ -z $current || ${current#*-} != "$revision" ]]; then
    version="0.0.$((latest + 1))"
    current="$version-$revision"
    mkdir "$stage/project" "$stage/web"
    git -C "$repo" archive HEAD | tar -x -C "$stage/project"
    sed -i "s/^config\/version=.*/config\/version=\"$version\"/" "$stage/project/project.godot"
    godot --headless --path "$stage/project" --editor --import
    godot --headless --path "$stage/project" --export-release Web "$stage/web/index.html"
    for file in index.html index.js index.wasm index.pck; do
        test -s "$stage/web/$file"
    done
    mv "$stage/web" "$releases/$current"
fi

version=${current%-*}
target="./releases/$current/?v=$version"
cat > "$stage/index.html" <<HTML
<!doctype html>
<html lang="ko">
<head>
  <meta charset="utf-8">
  <title>실바렌 모험기</title>
  <meta http-equiv="refresh" content="0; url=$target">
</head>
<body><a href="$target">실바렌 모험기 $version 시작</a></body>
</html>
HTML
mv "$stage/index.html" "$pages/index.html"
for release in "${previous[@]}"; do
    if [[ $release != "$releases/$current" ]]; then
        rm -rf -- "$release"
    fi
done
git -C "$pages" add -A -- index.html releases
echo "https://han9067.github.io/FantasyRPG1/releases/$current/?v=$version"
