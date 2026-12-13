#!/bin/zsh
set -euo pipefail
project_root="${0:A:h:h}"
cd "$project_root"

"$project_root/scripts/build.sh"

version_number="$(cat VERSION | tr -d '[:space:]')"
release_dir="$project_root/releases"
mkdir -p "$release_dir"

dmg_path="$release_dir/A-Music-Ball-${version_number}.dmg"
zip_path="$release_dir/A-Music-Ball-${version_number}-source.zip"
stage_dir="$project_root/build/dmg-stage"

rm -rf "$stage_dir" "$dmg_path" "$zip_path"
mkdir -p "$stage_dir"
ditto "$project_root/build/Music Ball.app" "$stage_dir/Music Ball.app"
ln -s /Applications "$stage_dir/Applications"
cp "$project_root/LICENSE" "$stage_dir/LICENSE.txt"
cp "$project_root/NOTICE" "$stage_dir/NOTICE.txt"

hdiutil create \
  -volname "A Music Ball ${version_number}" \
  -srcfolder "$stage_dir" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$dmg_path"

rm -rf "$stage_dir"

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git archive --format=zip --prefix="A-Music-Ball-${version_number}/" -o "$zip_path" HEAD -- ':!releases'
else
    (
      cd "$project_root"
      zip -r -y "$zip_path" . \
        -x ".git/*" ".build/*" "build/*" "releases/*" "*.DS_Store"
    )
fi

(
  cd "$release_dir"
  shasum -a 256 "$(basename "$dmg_path")" "$(basename "$zip_path")" > SHA256SUMS.txt
)

ls -lh "$release_dir"
cat "$release_dir/SHA256SUMS.txt"
