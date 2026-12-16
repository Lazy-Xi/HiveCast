#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
case "$(uname -m)" in
  x86_64) arch=x64 ;;
  aarch64) arch=arm64 ;;
  *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac
version=$(awk '/^version:/ { sub(/\r$/, "", $2); print $2; exit }' pubspec.yaml)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9_.-]+)?(\+[0-9]+)?$ ]] || { echo "Invalid pubspec version" >&2; exit 1; }
portable=false
if [[ ${1:-} == --portable-only ]]; then
  portable=true
  shift
else
  for tool in dpkg-deb rpmbuild desktop-file-validate; do
    command -v "$tool" >/dev/null || { echo "Missing $tool (or use --portable-only)" >&2; exit 1; }
  done
fi
dart tool/build_web.dart
flutter build linux --release "$@"
bundle="build/linux/$arch/release/bundle"
test -x "$bundle/hivecast"
mkdir -p dist
stage=$(mktemp -d dist/.linux-package.XXXXXXXX)
trap 'rm -rf -- "$stage"' EXIT
tar -C "$bundle" -czf "$stage/payload" .
digest=$(sha256sum "$stage/payload" | cut -d' ' -f1)
output="$stage/HiveCast-v$version-Linux-$arch.run"
printf '#!/bin/sh\nset -eu\ndigest=%s\n' "$digest" > "$output"
cat >> "$output" <<'LAUNCHER'
umask 077
cache=${XDG_CACHE_HOME:-"$HOME/.cache"}/icu.lazyxi.hivecast
target=$cache/$digest
if [ ! -x "$target/hivecast" ]; then
  mkdir -p "$cache"
  stage=$(mktemp -d "$cache/.extract.XXXXXXXX")
  trap 'rm -rf -- "$stage"' EXIT
  line=$(awk '/^__HIVECAST_ARCHIVE__$/ {print NR+1; exit}' "$0")
  tail -n +"$line" "$0" > "$stage/payload"
  (cd "$stage" && printf '%s  payload\n' "$digest" | sha256sum -c --status)
  mkdir "$stage/app"
  tar -xzf "$stage/payload" -C "$stage/app"
  mv -T "$stage/app" "$target" 2>/dev/null || test -x "$target/hivecast"
  rm -rf -- "$stage"
  trap - EXIT
fi
exec "$target/hivecast" "$@"
__HIVECAST_ARCHIVE__
LAUNCHER
cat "$stage/payload" >> "$output"
chmod 755 "$output"
if ! $portable; then
  bash scripts/linux_archive.sh "$bundle" "${output%.run}.tar.gz"
  bash scripts/linux_installers.sh "$bundle" "${output%.run}" "$version" "$arch"
fi
for file in "$stage"/HiveCast-*; do
  mv -f "$file" dist/
  echo "dist/${file##*/}"
done
