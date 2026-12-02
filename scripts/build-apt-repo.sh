#!/usr/bin/env bash
# Build a signed APT repository (plus the landing page) from a folder of .deb
# files. The result is a static site ready for GitHub Pages:
#
#   <out>/dists/stable/{Release,Release.gpg,InRelease}
#   <out>/dists/stable/main/binary-{amd64,arm64}/Packages{,.gz,.xz}
#   <out>/pool/main/z/<package>/<package>_<version>_<arch>.deb
#   <out>/zellij-deb.gpg   (binary keyring for signed-by=)
#   <out>/zellij-deb.asc   (the same key, ASCII-armoured)
#   <out>/zellij-deb.sources  (ready-made deb822 source file)
#   <out>/index.html
#
# The repository is rebuilt from scratch every time, so it can hold several
# versions of each package side by side (users can pin or downgrade).
#
# Usage: build-apt-repo.sh <debs-dir> <out-dir> <base-url>
#   The signing key must already be in the GnuPG keyring. If the keyring holds
#   more than one secret key, set SIGNING_KEY to the fingerprint to use.
#
# Needs: apt-ftparchive (apt-utils), gpg, gzip, xz, dpkg-deb.
set -euo pipefail
# On failure, report the line and command (as a GitHub annotation when in CI).
trap 'rc=$?; msg="build-apt-repo.sh line $LINENO: \`$BASH_COMMAND\` exited with $rc"; if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::error title=APT repository build::$msg"; else echo "error: $msg" >&2; fi' ERR

die() {
    if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::error title=APT repository build::$*"; fi
    echo "error: $*" >&2
    exit 1
}

debs_dir=${1:?usage: build-apt-repo.sh <debs-dir> <out-dir> <base-url>}
out_dir=${2:?missing output directory}
base_url=${3:?missing base URL}
base_url=${base_url%/}

here=$(cd "$(dirname "$0")/.." && pwd)
suite=stable
component=main
archs=(amd64 arm64)

key=${SIGNING_KEY:-$(gpg --batch --list-secret-keys --with-colons | awk -F: '/^fpr:/ && !done { print $10; done = 1 }')}
[[ -n "$key" ]] || die "no secret key in the GnuPG keyring"
echo "Signing with key $key"

debs_dir=$(cd "$debs_dir" && pwd)
shopt -s nullglob
debs=("$debs_dir"/*.deb)
(( ${#debs[@]} > 0 )) || die "no .deb files in $debs_dir"

rm -rf "$out_dir"
mkdir -p "$out_dir"
cd "$out_dir"

# --- Pool ------------------------------------------------------------------
for deb in "${debs[@]}"; do
    pkg=$(dpkg-deb -f "$deb" Package)
    dir="pool/$component/${pkg:0:1}/$pkg"
    mkdir -p "$dir"
    cp "$deb" "$dir/"
done

# --- Package indices -------------------------------------------------------
for arch in "${archs[@]}"; do
    dir="dists/$suite/$component/binary-$arch"
    mkdir -p "$dir"
    apt-ftparchive --arch "$arch" packages "pool/$component" > "$dir/Packages"
    gzip -9n -k "$dir/Packages"
    xz -9 -k "$dir/Packages"
done

# --- Release files, signed -------------------------------------------------
release_tmp=$(mktemp)
apt-ftparchive \
    -o APT::FTPArchive::Release::Origin="zellij-deb" \
    -o APT::FTPArchive::Release::Label="zellij-deb" \
    -o APT::FTPArchive::Release::Suite="$suite" \
    -o APT::FTPArchive::Release::Codename="$suite" \
    -o APT::FTPArchive::Release::Architectures="${archs[*]}" \
    -o APT::FTPArchive::Release::Components="$component" \
    -o APT::FTPArchive::Release::Description="Zellij packages built from upstream source" \
    release "dists/$suite" > "$release_tmp"
mv "$release_tmp" "dists/$suite/Release"

gpg --batch --yes --local-user "$key" --digest-algo SHA512 \
    --clearsign --output "dists/$suite/InRelease" "dists/$suite/Release"
gpg --batch --yes --local-user "$key" --digest-algo SHA512 \
    --armor --detach-sign --output "dists/$suite/Release.gpg" "dists/$suite/Release"

# --- Public key and source file --------------------------------------------
gpg --batch --export "$key" > zellij-deb.gpg
gpg --batch --armor --export "$key" > zellij-deb.asc

cat > zellij-deb.sources <<EOF
Types: deb
URIs: $base_url
Suites: $suite
Components: $component
Signed-By: /etc/apt/keyrings/zellij-deb.gpg
EOF

# --- Landing page ----------------------------------------------------------
latest=$(for deb in pool/*/*/*/*.deb; do dpkg-deb -f "$deb" Version; done | sort -V | tail -1)
fingerprint=$(gpg --batch --with-colons --fingerprint "$key" | awk -F: '/^fpr:/ && !done { print $10; done = 1 }')
pretty_fpr=$(sed -E 's/(.{4})/\1 /g; s/ $//' <<<"$fingerprint")

package_rows=""
for deb in $(printf '%s\n' pool/*/*/*/*.deb | sort -V -r); do
    name=$(basename "$deb")
    size=$(du -h "$deb" | cut -f1)
    package_rows+="<tr><td><a href=\"$deb\">$name</a></td><td>$size</td></tr>"$'\n'
done

BASE_URL="$base_url" LATEST_VERSION="$latest" KEY_FINGERPRINT="$pretty_fpr" \
PACKAGE_ROWS="$package_rows" python3 -I - "$here/site/index.html" index.html <<'PY'
import os, sys
src, dst = sys.argv[1], sys.argv[2]
page = open(src, encoding="utf-8").read()
for key in ("BASE_URL", "LATEST_VERSION", "KEY_FINGERPRINT", "PACKAGE_ROWS"):
    page = page.replace("@" + key + "@", os.environ[key])
open(dst, "w", encoding="utf-8").write(page)
PY

touch .nojekyll

echo "APT repository written to $out_dir (latest version $latest)"
