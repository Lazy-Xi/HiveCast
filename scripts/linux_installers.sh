#!/usr/bin/env bash
# Called by package_linux.sh with the same release bundle as the portable file.
set -euo pipefail
umask 022
bundle=$1
output=$2
version=$3
case "$4" in
  x64) deb_arch=amd64 ;;
  arm64) deb_arch=arm64 ;;
  *) exit 1 ;;
esac
base=${version%%+*}
base=${base/-/\~}
base=${base//-/.}
build=0
if [[ $version == *+* ]]; then build=${version##*+}; fi
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
root=$work/root
app=icu.lazyxi.hivecast
mkdir -p "$root/opt/hivecast" "$root/usr/bin" "$root/usr/share/applications"
cp -a "$bundle/." "$root/opt/hivecast/"
chmod -R u=rwX,go=rX "$root/opt/hivecast"
ln -s ../../opt/hivecast/hivecast "$root/usr/bin/hivecast"
icon=/usr/share/icons/hicolor/1024x1024/apps/$app.png
install -Dm644 assets/brand/hivecast.png "$root$icon"
desktop=/usr/share/applications/$app.desktop
cat > "$root$desktop" <<EOF
[Desktop Entry]
Type=Application
Name=HiveCast
Comment=Share screens on a local network
Comment[zh_CN]=在局域网内共享屏幕
Exec=/usr/bin/hivecast
Icon=$app
Terminal=false
Categories=Network;
EOF
desktop-file-validate "$root$desktop"

cat > "$work/hivecast.spec" <<EOF
%global debug_package %{nil}
%global _build_id_links none
%global __os_install_post %{nil}
%global __provides_exclude_from ^/opt/hivecast/lib/
%global __requires_exclude ^lib(flutter_linux_gtk|flutter_webrtc_plugin|webrtc)[.]so
Name: hivecast
Version: $base
Release: $build
Summary: LAN screen sharing for HiveCast
License: LicenseRef-HiveCast
URL: https://github.com/Lazy-Xi/HiveCast
Requires: gtk3, libglvnd-gles, libglvnd-egl, pulseaudio-libs, libXi

%description
Share and view screens on a local network.

%install
mkdir -p "%{buildroot}"
cp -a "%{_topdir}/root/." "%{buildroot}/"

%files
%defattr(-,root,root,-)
/opt/hivecast
/usr/bin/hivecast
$desktop
$icon
EOF
rpmbuild -bb --quiet --define "_topdir $work" "$work/hivecast.spec"
mv "$work"/RPMS/*/hivecast-*.rpm "$output.rpm"

mkdir "$root/DEBIAN"
cat > "$root/DEBIAN/control" <<EOF
Package: hivecast
Version: ${base//_/.}-$build
Architecture: $deb_arch
Section: net
Priority: optional
Maintainer: Lazy Xi <Lazy-Xi@users.noreply.github.com>
Homepage: https://github.com/Lazy-Xi/HiveCast
Installed-Size: $(du -sk "$root" | cut -f1)
Depends: libc6 (>= 2.35), libstdc++6, libgtk-3-0, libgles2, libegl1, libpulse0, libxi6,
 libxcomposite1, libxdamage1, libxrandr2, libdrm2, libgbm1, libwayland-egl1
Description: Share and view screens on a local network
EOF
dpkg-deb --root-owner-group -Zxz -z3 --build "$root" "$output.deb"
