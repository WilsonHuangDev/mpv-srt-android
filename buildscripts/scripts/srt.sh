#!/bin/bash -e

. ../../include/path.sh

build=_build$ndk_suffix

if [ "$1" == "build" ]; then
    true
elif [ "$1" == "clean" ]; then
    rm -rf $build
    exit 0
else
    exit 255
fi

mkdir -p $build
cd $build

case "$ndk_triple" in
    aarch64*) abi="arm64-v8a" ;;
    arm*)     abi="armeabi-v7a" ;;
    x86_64*)  abi="x86_64" ;;
    i686*)    abi="x86" ;;
esac

ndk_root=$(dirname $(dirname $(dirname $(which ${ndk_triple}-clang))))

cmake .. \
    -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$ndk_root/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI="$abi" \
    -DANDROID_PLATFORM=android-21 \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$prefix_dir" \
    -DCMAKE_FIND_ROOT_PATH="$prefix_dir" \
    -DENABLE_SHARED=OFF \
    -DENABLE_STATIC=ON \
    -DENABLE_APPS=OFF \
    -DENABLE_TESTING=OFF \
    -DENABLE_ENCRYPTION=ON \
    -DUSE_ENCLIB=mbedtls \
    -DENABLE_CXX_DEPS=ON

ninja -j$cores
ninja install

sed -i 's/^Libs:.*/Libs: -L${libdir} -lsrt -lmbedtls -lmbedx509 -lmbedcrypto -lc++_shared -lm/' "$prefix_dir/lib/pkgconfig/srt.pc"
