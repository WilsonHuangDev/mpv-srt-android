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

toolchain="$ANDROID_NDK_ROOT/build/cmake/android.toolchain.cmake"
if [ ! -f "$toolchain" ]; then
	echo "ERROR: android.toolchain.cmake not found at $toolchain"
	exit 1
fi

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

test_cc="$CC"
unset CC CXX

rm -rf $build
cmake -S . -B $build \
	-G Ninja \
	-DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
	-DCMAKE_TOOLCHAIN_FILE="$toolchain" \
	-DANDROID_ABI="$abi" \
	-DANDROID_PLATFORM=android-23 \
	-DANDROID_STL=c++_static \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_POSITION_INDEPENDENT_CODE=ON \
	-DCMAKE_INSTALL_PREFIX=/usr/local \
	-DCMAKE_INSTALL_LIBDIR=lib \
	-DCMAKE_INSTALL_INCLUDEDIR=include \
	-DCMAKE_FIND_ROOT_PATH="$prefix_dir" \
	-DCMAKE_PREFIX_PATH="$prefix_dir" \
	-DENABLE_SHARED=OFF \
	-DENABLE_STATIC=ON \
	-DENABLE_APPS=OFF \
	-DENABLE_TESTING=OFF \
	-DENABLE_EXAMPLES=OFF \
	-DENABLE_ENCRYPTION=ON \
	-DUSE_ENCLIB=mbedtls \
	-DSTATIC_MBEDTLS=ON \
	-DMBEDTLS_PREFIX="$prefix_dir" \
	-DMBEDTLS_INCLUDE_DIR="$prefix_dir/include" \
	-DMBEDTLS_LIB="$prefix_dir/lib/libmbedtls.a" \
	-DMBEDCRYPTO_LIB="$prefix_dir/lib/libmbedcrypto.a" \
	-DMBEDX509_LIB="$prefix_dir/lib/libmbedx509.a" \
	-DENABLE_CXX_DEPS=OFF

ninja -C $build -j$cores
DESTDIR="$prefix_dir" ninja -C $build install

# 生成干净的 srt.pc（适配 PKG_CONFIG_SYSROOT_DIR，避免 Libs.private 污染）
mkdir -p "$prefix_dir/lib/pkgconfig"
cat >"$prefix_dir/lib/pkgconfig/srt.pc" <<'EOF'
prefix=/usr/local
exec_prefix=${prefix}
libdir=${exec_prefix}/lib
includedir=${prefix}/include

Name: srt
Description: SRT library set
Version: 1.5.4
Libs: -L${libdir} -lsrt -lmbedtls -lmbedx509 -lmbedcrypto -lc++ -latomic -lm -ldl
Cflags: -I${includedir} -I${includedir}/srt
EOF

# 当场模拟 FFmpeg configure 的链接测试，确保 100% 可通过
echo "=== Verifying srt pkg-config & link ==="
pkg-config --exists --print-errors "srt >= 1.3.0"
tmp_c=$(mktemp --suffix=.c)
printf '#include <srt/srt.h>\nint main(void){return (int)(long)srt_socket;}\n' >"$tmp_c"
$test_cc $(pkg-config --cflags --static srt) "$tmp_c" $LDFLAGS -L"$prefix_dir/lib" $(pkg-config --libs --static srt) -o "${tmp_c}.out"
rm -f "$tmp_c" "${tmp_c}.out"
echo "=== srt link verification PASSED ==="
