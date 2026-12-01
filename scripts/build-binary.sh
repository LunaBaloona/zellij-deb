#!/usr/bin/env bash
# Build one Zellij release binary from source, the same way upstream builds
# its Linux GNU release assets: the default plugins are compiled to
# WebAssembly first, then the binary is cross-compiled with cargo-zigbuild
# against glibc 2.17, so it runs on every supported Debian and Ubuntu release.
#
# Needs: rustup, zig, cargo-zigbuild and protoc on PATH.
#
# Usage: build-binary.sh <zellij-source-dir> <rust-target> <full|no-web> <out-dir>
# Writes <out-dir>/zellij.
set -euo pipefail

src_dir=${1:?usage: build-binary.sh <src> <target> <full|no-web> <out-dir>}
target=${2:?missing rust target}
variant=${3:?missing variant (full or no-web)}
out_dir=${4:?missing output directory}

case "$target" in
    x86_64-unknown-linux-gnu|aarch64-unknown-linux-gnu) ;;
    *) echo "error: unsupported target $target" >&2; exit 1 ;;
esac

case "$variant" in
    full)   extra=() ;;
    no-web) extra=(--no-web) ;;
    *) echo "error: variant must be 'full' or 'no-web'" >&2; exit 1 ;;
esac

src_dir=$(cd "$src_dir" && pwd)
mkdir -p "$out_dir"
out_dir=$(cd "$out_dir" && pwd)

cd "$src_dir"
# Installs the toolchain pinned in upstream's rust-toolchain.toml
# (including the wasm32-wasip1 target for the plugins).
rustup toolchain install
rustup target add "$target"

cargo xtask ci cross "$target" "${extra[@]}"

bin="target/$target/release/zellij"
bash .github/scripts/check-gnu-binary.sh "$bin" 2.17

cp "$bin" "$out_dir/zellij"
echo "Built $variant zellij for $target -> $out_dir/zellij"
