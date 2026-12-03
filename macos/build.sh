#!/bin/sh
set -eu

macos_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo_dir=$(dirname -- "$macos_dir")
web_dir="$repo_dir/web"
app_dir="$repo_dir/build/macos/Hanzi Cards.app"
contents="$app_dir/Contents"

if [ ! -f "$web_dir/index.html" ]; then
    echo "Missing web/index.html in the repository." >&2
    exit 1
fi

mkdir -p "$contents/MacOS" "$contents/Resources/web"
xcrun --sdk macosx clang -fobjc-arc -Os -mmacosx-version-min=12.0 -arch arm64 -arch x86_64 \
    -Wall -Wextra -Werror -framework Cocoa -framework WebKit \
    "$macos_dir/HanziCards.m" "$macos_dir/TitleBar.m" "$macos_dir/ResizeGrip.m" -o "$contents/MacOS/HanziCards"
cp "$macos_dir/Info.plist" "$contents/Info.plist"
cp "$macos_dir/AppIcon.icns" "$contents/Resources/AppIcon.icns"
rsync -a --delete --exclude '.DS_Store' "$web_dir/" "$contents/Resources/web/"
codesign --force --sign - --timestamp=none "$app_dir"
codesign --verify --deep --strict "$app_dir"
printf '%s\n' "$app_dir"
