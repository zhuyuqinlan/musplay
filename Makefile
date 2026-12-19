# Musplay 常用开发、构建与打包操作。
# 运行 `make help` 查看所有目标。

FLUTTER ?= flutter
DEVICE  ?= linux
VERSION ?= $(shell sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml | head -n 1)
ARCH    ?= $(shell uname -m | sed -e 's/x86_64/amd64/' -e 's/aarch64/arm64/')
FLUTTER_ARCH ?= $(shell uname -m | sed -e 's/x86_64/x64/' -e 's/aarch64/arm64/')
BUNDLE_DIR ?= build/linux/$(FLUTTER_ARCH)/release/bundle
ANDROID_STORAGE_BASE_URL ?= https://storage.googleapis.com
SECRET_FILE ?= $(HOME)/.config/musplay/release-signing/private.asc
ANDROID_DEVICE ?= $(shell adb devices 2>/dev/null | awk 'NR>1 && $$2 == "device" {print $$1; exit}')

.DEFAULT_GOAL := help

.PHONY: help pub-get analyze test check fmt run run-linux run-android run-windows \
        build-linux build-apk build-apk-debug build-windows \
        linux-deb linux-rpm linux-appimage linux-packages \
        signing-key derive-android-keystore clean

help: ## 显示可用目标
	@echo "Musplay $(VERSION) 常用操作："
	@awk 'BEGIN {FS = ":.*## "}; /^[a-zA-Z0-9_-]+:.*## / {printf "  %-24s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

pub-get: ## 拉取 Flutter 依赖
	$(FLUTTER) pub get

analyze: ## 静态分析
	$(FLUTTER) analyze

test: ## 运行全部测试
	$(FLUTTER) test

check: analyze test ## 静态分析 + 全部测试

fmt: ## 格式化 Dart 代码
	dart format lib test

run: ## 运行应用（默认 Linux，可用 DEVICE=android/windows 覆盖）
	$(FLUTTER) run -d $(DEVICE)

run-linux: ## 运行 Linux 桌面端
	$(FLUTTER) run -d linux

run-android: ## 运行 Android 端（设备或模拟器）
	@test -n "$(ANDROID_DEVICE)" || (echo "未检测到已授权的 Android 设备，可用 ANDROID_DEVICE=<设备ID> 指定（通过 flutter devices 查看）" >&2; exit 2)
	$(FLUTTER) run -d $(ANDROID_DEVICE)

run-windows: ## 运行 Windows 桌面端（需 Windows 主机）
	$(FLUTTER) run -d windows

build-linux: ## 构建 Linux release
	$(FLUTTER) build linux --release

build-apk: ## 构建签名/调试 release APK（默认使用官方存储镜像）
	FLUTTER_STORAGE_BASE_URL=$(ANDROID_STORAGE_BASE_URL) $(FLUTTER) build apk --release

build-apk-debug: ## 构建 debug APK
	FLUTTER_STORAGE_BASE_URL=$(ANDROID_STORAGE_BASE_URL) $(FLUTTER) build apk --debug

build-windows: ## 构建 Windows release（需 Windows 主机）
	$(FLUTTER) build windows --release

linux-deb: build-linux ## 打包当前架构 DEB（需要 nfpm）
	@mkdir -p dist
	@sed -e "s|\$${BUNDLE_DIR}|$(CURDIR)/$(BUNDLE_DIR)|g" \
	     -e "s|\$${VERSION}|$(VERSION)|g" \
	     -e "s|\$${ARCH}|$(ARCH)|g" \
	     packaging/linux/nfpm.yaml > build/nfpm.yaml
	nfpm package --config build/nfpm.yaml --packager deb --target dist/musplay-$(VERSION)-linux-$(ARCH).deb

linux-rpm: build-linux ## 打包当前架构 RPM（需要 nfpm）
	@mkdir -p dist
	@sed -e "s|\$${BUNDLE_DIR}|$(CURDIR)/$(BUNDLE_DIR)|g" \
	     -e "s|\$${VERSION}|$(VERSION)|g" \
	     -e "s|\$${ARCH}|$(ARCH)|g" \
	     packaging/linux/nfpm.yaml > build/nfpm.yaml
	nfpm package --config build/nfpm.yaml --packager rpm --target dist/musplay-$(VERSION)-linux-$(ARCH).rpm

linux-appimage: build-linux ## 打包当前架构 AppImage
	@mkdir -p dist
	VERSION=$(VERSION) ARCH=$(ARCH) bash packaging/linux/build_appimage.sh \
	  "$(CURDIR)/$(BUNDLE_DIR)" "dist/musplay-$(VERSION)-linux-$(ARCH).AppImage"

linux-packages: linux-deb linux-rpm linux-appimage ## 打包当前架构 DEB + RPM + AppImage

signing-key: ## 生成无口令 GPG 发布密钥（输出保存为 GPG_PRIVATE_KEY Secret）
	./scripts/gen-signing-key.sh

derive-android-keystore: ## 从 GPG 私钥派生 Android 签名 keystore（默认用 signing-key 生成的 private.asc）
	@test -f "$(SECRET_FILE)" || (echo "未找到私钥文件: $(SECRET_FILE)，可先执行 make signing-key 或指定 SECRET_FILE=..." >&2; exit 2)
	./scripts/derive-android-keystore.sh "$(SECRET_FILE)" android

clean: ## 清理构建产物（build/ 与 dist/）
	$(FLUTTER) clean
	rm -rf dist build
