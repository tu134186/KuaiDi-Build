#!/bin/bash
# ============================================================
# 发布打包：一次产出「三件套」总包
#   解压后得到：KuaiDi-vX.Y/
#                 ├─ KuaiDi-vX.Y-源码.zip
#                 ├─ KuaiDi-vX.Y.ipa
#                 └─ kuaidi-daemon-vX.Y.deb
# 用法：./release.sh            （会先调用 build.sh 编译）
#       ./release.sh --skip-build  （已经编译过，直接打包）
# 只能在 macOS 上运行。
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

SKIP_BUILD=0
[ "${1:-}" = "--skip-build" ] && SKIP_BUILD=1

# ---- 1. 读取版本号（三处必须一致）----
VERSION=$(grep -E '^\s+MARKETING_VERSION:' kuaidi/project.yml | head -1 | sed -E 's/.*"(.*)".*/\1/')
DEB_VERSION=$(grep -E '^Version:' kuaidi/deb/control | head -1 | awk '{print $2}')
echo "App 版本: $VERSION   deb 版本: $DEB_VERSION"

case "$DEB_VERSION" in
  "$VERSION"|"$VERSION".0) ;;
  *) echo "⚠️  版本号不一致：App=$VERSION  deb=$DEB_VERSION，请先同步 kuaidi/project.yml 与 kuaidi/deb/control"; exit 1 ;;
esac

# ---- 2. 构建 ----
if [ "$SKIP_BUILD" -eq 0 ]; then
  ( cd "$ROOT" && ./build.sh )
fi

IPA="kuaidi/out/KuaiDi.ipa"
DEB="kuaidi/out/kuaidi-daemon.deb"
[ -f "$IPA" ] || { echo "找不到 $IPA，先运行 build.sh"; exit 1; }
[ -f "$DEB" ] || { echo "找不到 $DEB，先运行 build.sh"; exit 1; }

# ---- 3. 准备输出目录 ----
PKG_NAME="KuaiDi-v${VERSION}"
OUT="$ROOT/release"
rm -rf "$OUT"
mkdir -p "$OUT/$PKG_NAME"

cp "$IPA" "$OUT/$PKG_NAME/${PKG_NAME}.ipa"
cp "$DEB" "$OUT/$PKG_NAME/kuaidi-daemon-v${VERSION}.deb"

# ---- 4. 打源码 zip（内层文件夹也带版本号，排除构建产物）----
SRC_TMP="$(mktemp -d)"
INNER="${PKG_NAME}-源码"
cp -R "$ROOT" "$SRC_TMP/$INNER"
rm -rf "$SRC_TMP/$INNER/kuaidi/prod" "$SRC_TMP/$INNER/kuaidi/out" \
       "$SRC_TMP/$INNER/kuaidi/debroot" "$SRC_TMP/$INNER/kuaidi/"*.xcodeproj "$SRC_TMP/$INNER/release"
find "$SRC_TMP/$INNER" -name ".DS_Store" -delete
( cd "$SRC_TMP" && zip -qry "$OUT/$PKG_NAME/${PKG_NAME}-源码.zip" "$INNER" )
rm -rf "$SRC_TMP"

# ---- 5. 打总包 ----
( cd "$OUT" && zip -qry "${PKG_NAME}-三件套.zip" "$PKG_NAME" )

echo
echo "================ 发布完成 ================"
ls -lh "$OUT/${PKG_NAME}-三件套.zip"
echo
echo "总包内容："
unzip -l "$OUT/${PKG_NAME}-三件套.zip"
echo
echo "md5："
md5sum "$OUT/${PKG_NAME}-三件套.zip" "$OUT/$PKG_NAME"/* 2>/dev/null || \
  md5 "$OUT/${PKG_NAME}-三件套.zip" "$OUT/$PKG_NAME"/*
echo "=========================================="
