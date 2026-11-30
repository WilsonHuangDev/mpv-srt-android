#!/bin/bash -e

. ../../include/path.sh

if [ "$1" == "build" ]; then
    true
elif [ "$1" == "clean" ]; then
    rm -rf _build$ndk_suffix
    exit 0
else
    exit 255
fi

# 1. 优先通过 buildscripts 注入的 $CC 编译器定位 NDK 根目录，若未命中则直接查找 sdk/android-ndk-*
if [ -n "$CC" ] && command -v "${CC%% *}" >/dev/null 2>&1; then
    cc_path=$(command -v "${CC%% *}")
    # cc_path 形如 .../android-ndk-r27c/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android21-clang
    ndk_root=$(cd "$(dirname "$cc_path")/../../../../.." && pwd)
else
    ndk_root=$(ls -d "$PWD"/../../sdk/android-ndk-* | head -n 1)
fi

echo "Using NDK root: $ndk_root"
toolchain="$ndk_root/build/cmake/android.toolchain.cmake"
if [ ! -f "$toolchain" ]; then
    echo "ERROR: android.toolchain.cmake not found at $toolchain"
    exit 1
fi

# 2. 映射 Android ABI（注意 armv7l 的 ndk_triple 是 armv7a-linux-androideabi）
case "$ndk_triple" in
    aarch64*) abi="arm64-v8a" ;;
    arm*)     abi="armeabi-v7a" ;;
    x86_64*)  abi="x86_64" ;;
    i686*)    abi="x86" ;;
    *)
        echo "Unknown ndk_triple: $ndk_triple"
        exit 1
        ;;
esac

mkdir -p _build$ndk_suffix
cd _build$ndk_suffix

# 3. 使用 CMake 编译静态库 libsrt.a（挂载 prefix_dir 中已编好的 mbedtls）
cmake .. \
    -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$toolchain" \
    -DANDROID_ABI="$abi" \
    -DANDROID_PLATFORM=android-21 \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$prefix_dir" \
    -DCMAKE_FIND_ROOT_PATH="$prefix_dir" \
    -DCMAKE_PREFIX_PATH="$prefix_dir" \
    -DENABLE_SHARED=OFF \
    -DENABLE_STATIC=ON \
    -DENABLE_APPS=OFF \
    -DENABLE_TESTING=OFF \
    -DENABLE_ENCRYPTION=ON \
    -DUSE_ENCLIB=mbedtls \
    -DMbedTLS_INCLUDE_DIR="$prefix_dir/include" \
    -DMbedTLS_LIBRARY="$prefix_dir/lib/libmbedtls.a" \
    -DMbedCrypto_LIBRARY="$prefix_dir/lib/libmbedcrypto.a" \
    -DMbedX509_LIBRARY="$prefix_dir/lib/libmbedx509.a" \
    -DENABLE_CXX_DEPS=ON

ninja -j$cores
ninja install

# 4. 修正 pkg-config 文件 srt.pc，确保后续 FFmpeg 链接 libavformat.so 时自动拉入 mbedtls 与 C++ 标准库
if [ -f "$prefix_dir/lib/pkgconfig/srt.pc" ]; then
    sed -i 's|^Libs:.*|Libs: -L${libdir} -lsrt -lmbedtls -lmbedx509 -lmbedcrypto -lc++_shared -lm|' "$prefix_dir/lib/pkgconfig/srt.pc"
    sed -i '/^Requires.private:/d' "$prefix_dir/lib/pkgconfig/srt.pc"
    echo "=== Patched srt.pc ==="
    cat "$prefix_dir/lib/pkgconfig/srt.pc"
fi
