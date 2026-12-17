#!/usr/bin/env bash
# Build the klasp-bin wheel: packaging/klasp-bin/build_wheel.sh [output directory]
# (default: wheels/ at the top of the repository).
#
# It is compiled with GCC 13 from conda-forge against glibc 2.28, so that it
# runs on Linux distributions from 2018 on (RHEL 8, Debian 10, Ubuntu 20.04)
# whatever this machine has. Everything but libc and MPICH's libmpi is linked
# statically, OpenBLAS included.
#
# Needs uv, CMake 3.22 or newer, git, and mamba or conda (only for the
# compiler and OpenBLAS, installed once into an environment of their own).
#
# Environment variables:
#   KLASP_WHEEL_TOOLCHAIN  that environment (default: ~/.cache/klasp-wheel-toolchain)
#   CPM_SOURCE_CACHE       where the fetched sources are kept (default: ~/.cache/CPM)
#   CMAKE_BUILD_PARALLEL_LEVEL  compilation jobs (default: all cores)
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$(realpath -m "${1:-$here/../../wheels}")"
toolchain="${KLASP_WHEEL_TOOLCHAIN:-$HOME/.cache/klasp-wheel-toolchain}"
glibc=2.28
packages=("gxx_linux-64=13" "sysroot_linux-64=$glibc" "openblas=0.3.34")

[[ "$(uname -sm)" == "Linux x86_64" ]] || { echo "error: for Linux x86-64 only" >&2; exit 1; }

if [[ ! -x "$toolchain/bin/x86_64-conda-linux-gnu-g++" || ! -e "$toolchain/lib/libopenblas.a" ]]; then
    conda="$(command -v mamba || command -v conda || true)"
    [[ -n "$conda" ]] || { echo "error: mamba or conda is needed to install the compiler" >&2; exit 1; }
    "$conda" create -y -p "$toolchain" -c conda-forge --override-channels "${packages[@]}"
fi

# Not `conda activate`: it would add its own compiler flags.
export CC="$toolchain/bin/x86_64-conda-linux-gnu-gcc"
export CXX="$toolchain/bin/x86_64-conda-linux-gnu-g++"
export CMAKE_PREFIX_PATH="$toolchain"
export CPM_SOURCE_CACHE="${CPM_SOURCE_CACHE:-$HOME/.cache/CPM}"
export CMAKE_BUILD_PARALLEL_LEVEL="${CMAKE_BUILD_PARALLEL_LEVEL:-$(nproc)}"
unset CFLAGS CXXFLAGS CPPFLAGS MPI_HOME
# conda-forge's GCC puts an rpath to its own lib/ in every executable; GCC's
# original specs, which it keeps beside its own, do not.
LDFLAGS="-specs=$("$CXX" -print-file-name=builtin.specs)"
export LDFLAGS

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# BLAS_LIBRARIES given: with glibc 2.28 the static OpenBLAS needs libm and
# libpthread named after it, which CMake's search does not do.
uv build --wheel "$here" -Cbuild-dir="$tmp/build" -o "$tmp/dist" \
    -Ccmake.define.BLAS_LIBRARIES="$toolchain/lib/libopenblas.a;m;pthread"

# What the wheel's tag promises: no library but glibc's and MPICH's, no glibc
# symbol newer than $glibc, and no path of this machine in the RUNPATH.
python3 -m zipfile -e "$tmp"/dist/klasp_bin-*.whl "$tmp/wheel"
klasp="$(echo "$tmp"/wheel/klasp_bin-*.data/scripts/klasp)"
dynamic="$("$toolchain/bin/x86_64-conda-linux-gnu-readelf" -d "$klasp")"
needed="$(sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' <<< "$dynamic")"
runpath="$(sed -n 's/.*(R.*PATH).*\[\(.*\)\]/\1/p' <<< "$dynamic")"
newest="$("$toolchain/bin/x86_64-conda-linux-gnu-objdump" -T "$klasp" \
    | grep -oE 'GLIBC_[0-9.]+' | sed 's/GLIBC_//' | sort -uV | tail -1)"
echo "needs: $(tr '\n' ' ' <<< "$needed")| newest glibc symbol: $newest | RUNPATH: $runpath"
extra="$(grep -vE '^(libmpi\.so\.12|lib(c|m|dl|rt|pthread)\.so\.[0-9]+|ld-linux-x86-64\.so\.2)$' <<< "$needed" || true)"
[[ -z "$extra" ]] || { echo "error: the wheel needs other libraries: $extra" >&2; exit 1; }
[[ "$runpath" == '$ORIGIN/../lib' ]] || { echo "error: unexpected RUNPATH" >&2; exit 1; }
[[ "$(printf '%s\n' "$newest" "$glibc" | sort -V | tail -1)" == "$glibc" ]] \
    || { echo "error: needs glibc $newest" >&2; exit 1; }

uvx --from wheel wheel tags --remove --platform-tag "manylinux_${glibc/./_}_x86_64" "$tmp"/dist/klasp_bin-*.whl
mkdir -p "$out"
cp "$tmp"/dist/klasp_bin-*.whl "$out/"
ls -l "$out"/klasp_bin-*.whl
