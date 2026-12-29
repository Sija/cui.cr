#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

# What came after CUI 1.6.0 is not in a release yet.
revision=f6e58e61ab16ee3f4a51ab1eb6266c65f8a78d25

if [ ! -e lib/cui-native/.git ]; then
  git init --quiet lib/cui-native
fi

if [ "$(git -C lib/cui-native rev-parse --quiet --verify HEAD)" != "$revision" ]; then
  if [ -n "$(git -C lib/cui-native status --porcelain)" ]; then
    echo 'lib/cui-native has changes. Delete it to get the CUI that this version needs.' >&2
    exit 1
  fi
  git -C lib/cui-native fetch --quiet --depth 1 https://github.com/yappologistic/CUI.git "$revision"
  git -C lib/cui-native checkout --quiet --detach "$revision"
fi

set -- -DCUI_BUILD_EXAMPLES=OFF -DCUI_BUILD_TESTS=OFF -DCMAKE_BUILD_TYPE=Release

if [ "$(uname -s)" = Darwin ]; then
  # Match the compiler's minimum, not the host patch release cached by CMake.
  target=${MACOSX_DEPLOYMENT_TARGET:-}

  if [ -z "$target" ]; then
    target=$("${CC:-cc}" -dM -E -x c /dev/null | awk '
      $2 == "__ENVIRONMENT_MAC_OS_X_VERSION_MIN_REQUIRED__" {
        printf "%d.%d", int($3 / 10000), int($3 / 100) % 100
      }')
  fi
  if [ -n "$target" ]; then
    set -- "$@" "-DCMAKE_OSX_DEPLOYMENT_TARGET=$target"
  fi
fi

cmake -S lib/cui-native -B lib/native-build "$@"
cmake --build lib/native-build --config Release --target cui --parallel 4
