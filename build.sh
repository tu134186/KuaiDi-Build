#!/bin/bash
# 一键构建：KuaiDi.ipa + kuaidi-daemon.deb
# 只在 macOS 上可用（需要 Xcode 的 iOS SDK）。缺什么工具会提示。
set -euo pipefail
cd "$(dirname "$0")"
cd kuaidi

need() { command -v "$1" >/dev/null 2>&1 || { echo "缺少工具: $1  （brew install $2）"; exit 1; }; }
need xcodebuild "Xcode"
need xcodegen xcodegen
need ldid ldid
need dpkg-deb dpkg

echo "== 1/5 生成工程 =="
xcodegen generate --spec project.yml

echo "== 2/5 编译 App + 小组件 =="
rm -rf prod
xcodebuild -project KuaiDi.xcodeproj -target KuaiDi \
  -configuration Release -sdk iphoneos \
  CONFIGURATION_BUILD_DIR="$PWD/prod" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  ONLY_ACTIVE_ARCH=NO ARCHS=arm64 build

echo "== 3/5 编译守护进程 =="
xcodebuild -project KuaiDi.xcodeproj -target KuaiDiDaemon \
  -configuration Release -sdk iphoneos \
  CONFIGURATION_BUILD_DIR="$PWD/prod" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  ONLY_ACTIVE_ARCH=NO ARCHS=arm64 build

echo "== 4/5 签名（这一步不能省，否则装上一开机就闪退）=="
APP="prod/KuaiDi.app"
ldid -SKuaiDi.entitlements "$APP/KuaiDi"
if [ -d "$APP/PlugIns/KuaiDiWidget.appex" ]; then
  ldid -SWidget/Widget.entitlements "$APP/PlugIns/KuaiDiWidget.appex/KuaiDiWidget"
fi
ldid -SDaemon/Daemon.entitlements prod/KuaiDiDaemon
echo "--- 校验权限 ---"
ldid -e "$APP/KuaiDi" | grep -q "platform-application" && echo "app: platform-application OK" || { echo "app 缺 platform-application!"; exit 1; }

echo "== 5/5 打包 =="
rm -rf out && mkdir -p out/Payload
cp -R "$APP" out/Payload/
(cd out && zip -qry KuaiDi.ipa Payload)

ROOT=debroot; rm -rf "$ROOT"
mkdir -p "$ROOT/DEBIAN" "$ROOT/var/jb/usr/libexec/KuaiDiDaemon.app" "$ROOT/var/jb/Library/LaunchDaemons"
cp deb/control "$ROOT/DEBIAN/control"
cp deb/postinst deb/postrm "$ROOT/DEBIAN/"
chmod 755 "$ROOT/DEBIAN/postinst" "$ROOT/DEBIAN/postrm"
cp prod/KuaiDiDaemon "$ROOT/var/jb/usr/libexec/KuaiDiDaemon.app/KuaiDiDaemon"
chmod 755 "$ROOT/var/jb/usr/libexec/KuaiDiDaemon.app/KuaiDiDaemon"
cp deb/DaemonBundle-Info.plist "$ROOT/var/jb/usr/libexec/KuaiDiDaemon.app/Info.plist"
cp deb/com.minis.kuaidi.daemon.plist "$ROOT/var/jb/Library/LaunchDaemons/"
dpkg-deb -b "$ROOT" out/kuaidi-daemon.deb

echo
echo "完成："
ls -lh out/KuaiDi.ipa out/kuaidi-daemon.deb
md5sum out/KuaiDi.ipa out/kuaidi-daemon.deb 2>/dev/null || md5 out/KuaiDi.ipa out/kuaidi-daemon.deb
