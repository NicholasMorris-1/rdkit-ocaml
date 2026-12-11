#!/usr/bin/env bash
set -euo pipefail

RDKIT_SRC="$(pwd)/vendor/rdkit"
RDKIT_BUILD="$(pwd)/build/rdkit"
RDKIT_INSTALL="$(pwd)/install/rdkit"

mkdir -p "$RDKIT_BUILD"

# Nix store paths change when nixpkgs updates (e.g. gcc 15.2 -> 15.3), and the
# old ones get garbage-collected. CMake caches the absolute compiler path, so a
# stale cache points at a compiler that no longer exists. Detect that and wipe
# the cache so CMake re-detects the compiler from the current nix-shell.
CACHE="$RDKIT_BUILD/CMakeCache.txt"
if [[ -f "$CACHE" ]]; then
  for var in CMAKE_C_COMPILER CMAKE_CXX_COMPILER; do
    cached="$(sed -n "s/^${var}:[A-Z]*=//p" "$CACHE")"
    if [[ -n "$cached" && ! -x "$cached" ]]; then
      echo "Stale CMake cache ($var=$cached no longer exists); clearing it."
      rm -rf "$CACHE" "$RDKIT_BUILD/CMakeFiles"
      break
    fi
  done
fi

cmake -S "$RDKIT_SRC" -B "$RDKIT_BUILD" \
  -DRDK_BUILD_CFFI_LIB=ON \
  -DRDK_BUILD_PYTHON_WRAPPERS=OFF \
  -DRDK_BUILD_PYCAIRO=OFF \
  -DRDK_BUILD_TESTS=OFF \
  -DRDK_BUILD_DOCS=OFF \
  -DRDK_BUILD_CPP_TESTS=OFF \
  -DRDK_INSTALL_STATIC_LIBS=OFF \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$RDKIT_INSTALL"

cmake --build "$RDKIT_BUILD" -- -j"$(nproc)"
cmake --install "$RDKIT_BUILD"

echo "--------------------------------------"
echo "RDKit built and installed to $RDKIT_INSTALL"
echo "librdkitcffi.so:"
find "$RDKIT_INSTALL" -name "librdkitcffi*"
echo "--------------------------------------"
