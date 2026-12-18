#!/bin/bash
set -eu
mkdir -p .build
cd .build
if ! test -f zstd-1.5.7/lib/zstd.h; then
 curl -fLsS "https://codeload.github.com/facebook/zstd/tar.gz/refs/tags/v1.5.7" -o zstd.tar.gz
 echo "37d7284556b20954e56e1ca85b80226768902e2edabd3b649e9e72c0c9012ee3  zstd.tar.gz" | shasum -a 256 -c -
 tar xf zstd.tar.gz
fi
if ! test -f zstd-1.5.7/lib/libzstd.a; then
 MACOSX_DEPLOYMENT_TARGET=14.0 make -s -j4 -C zstd-1.5.7/lib libzstd.a ZSTD_LEGACY_SUPPORT=0 ZSTD_LIB_COMPRESSION=0 ZSTD_LIB_DICTBUILDER=0 ZSTD_LIB_DEPRECATED=0
fi
