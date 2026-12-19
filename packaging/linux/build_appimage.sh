#!/usr/bin/env bash
set -euo pipefail

# 构建 Linux AppImage。
# 用法：packaging/linux/build_appimage.sh <bundle_dir> <output_file>
# 环境变量：VERSION、APPIMAGE_ARCH（x86_64 / aarch64）

BUNDLE_DIR="${1:?bundle dir required}"
OUTPUT_FILE="${2:?output file required}"
VERSION="${VERSION:?VERSION required}"
ARCH="${ARCH:?ARCH required}" # amd64 / arm64

case "$ARCH" in
  amd64)
    APPIMAGE_ARCH="x86_64"
    TOOL_ARCH="x86_64"
    ;;
  arm64)
    APPIMAGE_ARCH="aarch64"
    TOOL_ARCH="aarch64"
    ;;
  *)
    echo "Unsupported ARCH: $ARCH" >&2
    exit 1
    ;;
esac

TOOL_URL="https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-${TOOL_ARCH}.AppImage"
TOOL_PATH="${TMPDIR:-/tmp}/appimagetool-${TOOL_ARCH}.AppImage"
if [ ! -x "$TOOL_PATH" ]; then
  curl -fsSL "$TOOL_URL" -o "$TOOL_PATH"
  chmod +x "$TOOL_PATH"
fi
# 避免依赖 FUSE：直接解包运行。
TOOL_DIR="${TMPDIR:-/tmp}/appimagetool-${TOOL_ARCH}-extracted"
if [ ! -x "$TOOL_DIR/squashfs-root/AppRun" ]; then
  rm -rf "$TOOL_DIR"
  mkdir -p "$TOOL_DIR"
  (cd "$TOOL_DIR" && "$TOOL_PATH" --appimage-extract >/dev/null)
fi

APPDIR="${TMPDIR:-/tmp}/musplay-AppDir-${ARCH}"
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin"
cp -a "$BUNDLE_DIR"/. "$APPDIR/usr/bin/"
chmod +x "$APPDIR/usr/bin/musplay"
cp packaging/linux/AppRun "$APPDIR/AppRun"
chmod +x "$APPDIR/AppRun"
# GNOME / xdg-desktop-portal 的 GlobalShortcuts 要求未沙箱应用的 .desktop
# 文件名与 GTK application id 一致，AppImage 内桌面入口使用反向域名文件名。
cp packaging/linux/musplay.desktop "$APPDIR/com.zhuyuqinlan.musplay.desktop"
cp assets/icons/app_icon_512.png "$APPDIR/musplay.png"
cp assets/icons/app_icon_512.png "$APPDIR/.DirIcon"
mkdir -p "$APPDIR/usr/share/icons/hicolor/512x512/apps"
cp assets/icons/app_icon_512.png "$APPDIR/usr/share/icons/hicolor/512x512/apps/musplay.png"

mkdir -p "$(dirname "$OUTPUT_FILE")"
ARCH="$APPIMAGE_ARCH" "$TOOL_DIR/squashfs-root/AppRun" --no-appstream "$APPDIR" "$OUTPUT_FILE"
chmod +x "$OUTPUT_FILE"
