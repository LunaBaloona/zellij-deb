#!/usr/bin/env bash
# Replace upstream's [package.metadata.deb*] tables in Zellij's Cargo.toml
# with ours (packaging/cargo-deb.toml).
#
# Usage: prepare-manifest.sh <zellij-source-dir>
set -euo pipefail

src_dir=${1:?usage: prepare-manifest.sh <zellij-source-dir>}
here=$(cd "$(dirname "$0")/.." && pwd)
manifest="$src_dir/Cargo.toml"
metadata="$here/packaging/cargo-deb.toml"

[[ -f "$manifest" ]] || { echo "error: $manifest not found" >&2; exit 1; }

# Drop every table whose header is [package.metadata.deb] or
# [package.metadata.deb.<anything>], keeping everything else as it is.
# Table headers start at column 0; indented lines such as array items do not
# end a table.
awk '
    /^\[/ { skip = ($0 ~ /^\[package\.metadata\.deb([.\]])/) }
    !skip
' "$manifest" > "$manifest.tmp"
cat "$metadata" >> "$manifest.tmp"
mv "$manifest.tmp" "$manifest"

echo "Applied $metadata to $manifest"
