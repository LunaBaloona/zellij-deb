#!/usr/bin/env bash
# Turn the built Zellij binaries into .deb packages with cargo-deb.
#
# Usage: package.sh <zellij-source-dir> <bins-dir> <out-dir> <debian-revision>
#
# <bins-dir> must hold one sub-directory per build, each containing a
# `zellij` binary:
#   bin-full-x86_64-unknown-linux-gnu/zellij
#   bin-no-web-x86_64-unknown-linux-gnu/zellij
#   bin-full-aarch64-unknown-linux-gnu/zellij
#   bin-no-web-aarch64-unknown-linux-gnu/zellij
#
# Must run on an x86_64 machine: the x86_64 binary is run to generate the
# shell completions and the man page, which are the same on every
# architecture.
#
# Needs: cargo-deb, help2man (set ZELLIJ_DEB_SKIP_MAN=1 to use a placeholder
# man page for local testing).
set -euo pipefail

src_dir=${1:?usage: package.sh <src> <bins-dir> <out-dir> <revision>}
bins_dir=${2:?missing bins directory}
out_dir=${3:?missing output directory}
revision=${4:?missing Debian revision}

[[ "$revision" =~ ^[0-9]+$ ]] || { echo "error: revision must be a number" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
src_dir=$(cd "$src_dir" && pwd)
bins_dir=$(cd "$bins_dir" && pwd)
mkdir -p "$out_dir"
out_dir=$(cd "$out_dir" && pwd)

targets=(x86_64-unknown-linux-gnu aarch64-unknown-linux-gnu)
variants=(full no-web)

for t in "${targets[@]}"; do
    for v in "${variants[@]}"; do
        [[ -f "$bins_dir/bin-$v-$t/zellij" ]] || {
            echo "error: missing $bins_dir/bin-$v-$t/zellij" >&2; exit 1; }
        # Workflow artifacts lose the executable bit.
        chmod +x "$bins_dir/bin-$v-$t/zellij"
    done
done

"$here/prepare-manifest.sh" "$src_dir"

version=$(cargo metadata --manifest-path "$src_dir/Cargo.toml" --format-version 1 --no-deps \
    | python3 -I -c 'import json,sys; print(next(p["version"] for p in json.load(sys.stdin)["packages"] if p["name"] == "zellij"))')
echo "Packaging zellij $version-$revision"
sed -i "s/@DEB_VERSION@/$version-$revision/g" "$src_dir/Cargo.toml"

# --- Shell completions and man page, generated from the x86_64 build -------
host_bin="$bins_dir/bin-full-x86_64-unknown-linux-gnu/zellij"
extra="$src_dir/debian-extra"
rm -rf "$extra"
mkdir -p "$extra/completions" "$extra/man"

reported=$("$host_bin" --version)
[[ "$reported" == "zellij $version" ]] || {
    echo "error: binary reports '$reported', expected 'zellij $version'" >&2; exit 1; }

# Run with a throw-away HOME so nothing is read from or written to the
# build machine's real configuration.
scratch_home=$(mktemp -d)
trap 'rm -rf "$scratch_home"' EXIT
run_zellij() { HOME="$scratch_home" XDG_CONFIG_HOME="$scratch_home/.config" "$host_bin" "$@"; }

run_zellij setup --generate-completion bash > "$extra/completions/zellij.bash"
run_zellij setup --generate-completion zsh  > "$extra/completions/_zellij"
run_zellij setup --generate-completion fish > "$extra/completions/zellij.fish"

if [[ "${ZELLIJ_DEB_SKIP_MAN:-0}" == 1 ]]; then
    printf '.TH ZELLIJ 1\n.SH NAME\nzellij \\- terminal workspace\n' > "$extra/man/zellij.1"
else
    wrapper="$scratch_home/zellij"
    printf '#!/bin/sh\nHOME=%q XDG_CONFIG_HOME=%q exec %q "$@"\n' \
        "$scratch_home" "$scratch_home/.config" "$host_bin" > "$wrapper"
    chmod +x "$wrapper"
    help2man --no-info --section 1 \
        --name "a terminal workspace with batteries included" \
        --source "Zellij $version" \
        --version-string "zellij $version" \
        "$wrapper" > "$extra/man/zellij.1"
fi
gzip -9n -f "$extra/man/zellij.1"

# --- Build the packages ----------------------------------------------------
for t in "${targets[@]}"; do
    for v in "${variants[@]}"; do
        mkdir -p "$src_dir/target/$t/release"
        install -m 755 "$bins_dir/bin-$v-$t/zellij" "$src_dir/target/$t/release/zellij"

        args=(--manifest-path "$src_dir/Cargo.toml" --no-build --no-strip
              --target "$t" --deb-revision "$revision" --output "$out_dir")
        [[ "$v" == no-web ]] && args+=(--variant no-web)

        cargo deb "${args[@]}"
    done
done

echo
echo "Packages in $out_dir:"
ls -l "$out_dir"/*.deb
