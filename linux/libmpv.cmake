# Bundled LGPL libmpv for Linux.
#
# 来源：https://github.com/ales-drnz/mpv_audio_kit/releases/tag/libmpv-r29
# 许可证：LGPL-3.0-or-later（完整许可证与源码信息见 third_party/libmpv/）。
# 构建时下载并校验 SHA-256，然后随应用 bundle 的 lib/ 目录分发，
# 运行时不依赖系统安装的 mpv / libmpv。

set(LIBMPV_RELEASE "libmpv-r29")
set(LIBMPV_BASE_URL
  "https://github.com/ales-drnz/mpv_audio_kit/releases/download/${LIBMPV_RELEASE}")

if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|amd64|AMD64)$")
  set(LIBMPV_ASSET "libmpv_linux-x86_64.so")
  set(LIBMPV_SHA256 "566156c41224a8616996092008540c731d040e7be755a8e631de63a730c14b51")
elseif(CMAKE_SYSTEM_PROCESSOR MATCHES "^(aarch64|arm64|ARM64)$")
  set(LIBMPV_ASSET "libmpv_linux-aarch64.so")
  set(LIBMPV_SHA256 "2a06f5afc251c2f6f0a9984cd3b537d5bbf98bc2e9bfeebd3b7de4f161cff1cd")
else()
  message(FATAL_ERROR
    "Unsupported Linux architecture for bundled libmpv: ${CMAKE_SYSTEM_PROCESSOR}")
endif()

set(LIBMPV_LOCAL_PATH "" CACHE FILEPATH
  "Optional local libmpv shared library; skips the download when set.")

if(DEFINED ENV{XDG_CACHE_HOME} AND NOT "$ENV{XDG_CACHE_HOME}" STREQUAL "")
  set(LIBMPV_CACHE_DIR "$ENV{XDG_CACHE_HOME}/musplay/libmpv")
elseif(DEFINED ENV{HOME} AND NOT "$ENV{HOME}" STREQUAL "")
  set(LIBMPV_CACHE_DIR "$ENV{HOME}/.cache/musplay/libmpv")
else()
  set(LIBMPV_CACHE_DIR "${CMAKE_BINARY_DIR}/libmpv-cache")
endif()

set(LIBMPV_CACHE_FILE "${LIBMPV_CACHE_DIR}/${LIBMPV_ASSET}")
file(MAKE_DIRECTORY "${LIBMPV_CACHE_DIR}")

set(LIBMPV_SOURCE_FILE "")
if(LIBMPV_LOCAL_PATH AND EXISTS "${LIBMPV_LOCAL_PATH}")
  message(STATUS "Using local libmpv: ${LIBMPV_LOCAL_PATH}")
  set(LIBMPV_SOURCE_FILE "${LIBMPV_LOCAL_PATH}")
else()
  set(_libmpv_need_download TRUE)
  if(EXISTS "${LIBMPV_CACHE_FILE}")
    file(SHA256 "${LIBMPV_CACHE_FILE}" _libmpv_existing_hash)
    if(_libmpv_existing_hash STREQUAL LIBMPV_SHA256)
      set(_libmpv_need_download FALSE)
    endif()
  endif()

  if(_libmpv_need_download)
    message(STATUS "Downloading bundled libmpv (${LIBMPV_ASSET})...")
    file(DOWNLOAD "${LIBMPV_BASE_URL}/${LIBMPV_ASSET}" "${LIBMPV_CACHE_FILE}"
      EXPECTED_HASH SHA256=${LIBMPV_SHA256}
      TLS_VERIFY ON
      STATUS _libmpv_download_status
      SHOW_PROGRESS)
    list(GET _libmpv_download_status 0 _libmpv_download_code)
    if(NOT _libmpv_download_code EQUAL 0)
      file(REMOVE "${LIBMPV_CACHE_FILE}")
      list(GET _libmpv_download_status 1 _libmpv_download_error)
      message(FATAL_ERROR
        "Failed to download bundled libmpv (${LIBMPV_ASSET}): ${_libmpv_download_error}\n"
        "Check your network or configure with -DLIBMPV_LOCAL_PATH=/path/to/libmpv.so.2")
    endif()
  endif()
  set(LIBMPV_SOURCE_FILE "${LIBMPV_CACHE_FILE}")
endif()

set(LIBMPV_BUNDLED_LIBRARY "${CMAKE_BINARY_DIR}/libmpv/libmpv.so.2")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/libmpv")
configure_file("${LIBMPV_SOURCE_FILE}" "${LIBMPV_BUNDLED_LIBRARY}" COPYONLY)
message(STATUS "Bundled libmpv ready: ${LIBMPV_BUNDLED_LIBRARY}")
