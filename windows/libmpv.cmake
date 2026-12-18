# Bundled LGPL libmpv for Windows (x86_64 / arm64).
#
# 来源：https://github.com/ales-drnz/mpv_audio_kit/releases/tag/libmpv-r29
# 许可证：LGPL-3.0-or-later（完整许可证与源码信息见 third_party/libmpv/）。
# 构建时下载并校验 SHA-256，替换 media_kit_libs_windows_audio 自带的旧库，
# 使 Windows arm64 也能使用纯音频 libmpv，运行时不依赖系统安装的 mpv。

set(MUSPLAY_LIBMPV_RELEASE "libmpv-r29")
set(MUSPLAY_LIBMPV_BASE_URL
  "https://github.com/ales-drnz/mpv_audio_kit/releases/download/${MUSPLAY_LIBMPV_RELEASE}")

string(TOLOWER "${CMAKE_SYSTEM_PROCESSOR}" _musplay_arch)
if(_musplay_arch MATCHES "^(amd64|x86_64|x64)$")
  set(MUSPLAY_LIBMPV_ASSET "libmpv_windows-x86_64.dll")
  set(MUSPLAY_LIBMPV_SHA256
    "0a3bf84ee627c38760c52f65bf9a5d901ed0a0464d460638a03740f6d51705fb")
elseif(_musplay_arch MATCHES "^(arm64|aarch64)$")
  set(MUSPLAY_LIBMPV_ASSET "libmpv_windows-arm64.dll")
  set(MUSPLAY_LIBMPV_SHA256
    "2bc17028aaf8892c90a83165565be6b8f8fc69dbdb21141f1d9ad596068af131")
else()
  message(FATAL_ERROR
    "Unsupported Windows architecture for bundled libmpv: ${CMAKE_SYSTEM_PROCESSOR}")
endif()

set(MUSPLAY_LIBMPV_DIR "${CMAKE_BINARY_DIR}/libmpv-r29")
set(MUSPLAY_LIBMPV_DLL "${MUSPLAY_LIBMPV_DIR}/libmpv-2.dll")
file(MAKE_DIRECTORY "${MUSPLAY_LIBMPV_DIR}")

set(_musplay_libmpv_need_download TRUE)
if(EXISTS "${MUSPLAY_LIBMPV_DLL}")
  file(SHA256 "${MUSPLAY_LIBMPV_DLL}" _musplay_libmpv_hash)
  if(_musplay_libmpv_hash STREQUAL MUSPLAY_LIBMPV_SHA256)
    set(_musplay_libmpv_need_download FALSE)
  endif()
endif()

if(_musplay_libmpv_need_download)
  message(STATUS "Downloading bundled libmpv for Windows (${MUSPLAY_LIBMPV_ASSET})...")
  file(DOWNLOAD
    "${MUSPLAY_LIBMPV_BASE_URL}/${MUSPLAY_LIBMPV_ASSET}"
    "${MUSPLAY_LIBMPV_DLL}"
    EXPECTED_HASH SHA256=${MUSPLAY_LIBMPV_SHA256}
    TLS_VERIFY ON
    STATUS _musplay_libmpv_status
    SHOW_PROGRESS)
  list(GET _musplay_libmpv_status 0 _musplay_libmpv_code)
  if(NOT _musplay_libmpv_code EQUAL 0)
    file(REMOVE "${MUSPLAY_LIBMPV_DLL}")
    list(GET _musplay_libmpv_status 1 _musplay_libmpv_error)
    message(FATAL_ERROR
      "Failed to download bundled libmpv (${MUSPLAY_LIBMPV_ASSET}): ${_musplay_libmpv_error}")
  endif()
endif()

message(STATUS "Bundled libmpv ready: ${MUSPLAY_LIBMPV_DLL}")

# 替换 media_kit_libs_windows_audio 提供的旧版 x64 libmpv。
set(_musplay_bundled_libraries)
foreach(_lib ${PLUGIN_BUNDLED_LIBRARIES})
  if(_lib MATCHES "libmpv-2\\.dll$")
    list(APPEND _musplay_bundled_libraries "${MUSPLAY_LIBMPV_DLL}")
  else()
    list(APPEND _musplay_bundled_libraries "${_lib}")
  endif()
endforeach()
set(PLUGIN_BUNDLED_LIBRARIES "${_musplay_bundled_libraries}")
