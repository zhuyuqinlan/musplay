#!/bin/sh
# 卸载前清理 Musplay 注册的全局快捷键。
#
# KDE KGlobalAccel 会把 GlobalShortcuts portal 注册的快捷键持久化到
# kglobalshortcutsrc；调用 Component.cleanUp 会移除该组件下所有未激活
# （应用已退出）的动作。非 KDE 桌面、KGlobalAccel 未运行或从未注册过
# 快捷键时调用失败，直接忽略。

if [ "$1" != remove ] && [ "$1" != "0" ] && [ -n "$1" ]; then
    # rpm 传 $1=0 表示卸载；deb 传 remove。升级等场景跳过。
    case "$1" in
        upgrade | "1") exit 0 ;;
    esac
fi

# 依次尝试 DBus 会话总线上的 KDE 全局快捷键服务（不同发行版工具名不同）。
clean_kde_shortcuts() {
    if command -v gdbus >/dev/null 2>&1; then
        gdbus call --session \
            --dest org.kde.kglobalaccel \
            --object-path /component/com_zhuyuqinlan_musplay \
            --method org.kde.kglobalaccel.Component.cleanUp >/dev/null 2>&1
        return $?
    fi
    if command -v dbus-send >/dev/null 2>&1; then
        dbus-send --session --print-reply \
            --dest=org.kde.kglobalaccel \
            /component/com_zhuyuqinlan_musplay \
            org.kde.kglobalaccel.Component.cleanUp >/dev/null 2>&1
        return $?
    fi
    return 1
}

if [ -n "$DISPLAY" ] || [ -n "$WAYLAND_DISPLAY" ]; then
    DBUS_STARTER_BUS_TYPE=session clean_kde_shortcuts || true
fi

exit 0
