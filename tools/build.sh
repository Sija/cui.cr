#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ ! -d lib/cui-native ]; then
  git clone --quiet --depth 1 --branch v1.6.0 https://github.com/yappologistic/CUI.git lib/cui-native
fi
if [ "$(git -C lib/cui-native rev-parse HEAD)" != 29d34e4ba6194511325eec8626993536b2118cc8 ]; then
  echo 'Expected CUI v1.6.0 in lib/cui-native' >&2
  exit 1
fi
cmake -S lib/cui-native -B lib/native-build -DCUI_BUILD_EXAMPLES=OFF -DCUI_BUILD_TESTS=OFF -DCMAKE_BUILD_TYPE=Release
cmake --build lib/native-build --config Release --target cui --parallel 4
