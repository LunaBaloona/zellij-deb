# zellij-deb

Debian and Ubuntu packages for [Zellij](https://zellij.dev), built from the
unmodified upstream source, with an APT repository hosted on GitHub Pages.

- **Packages:** `zellij` (full build) and `zellij-no-web` (without the web server)
- **Architectures:** amd64 and arm64
- **Works on:** Debian 12+, Ubuntu 22.04+ and derivatives (the binaries need glibc 2.17 or newer)
- **Repository:** <https://lunabaloona.github.io/zellij-deb/>

This is an independent packaging project, not an official Zellij release.

## Install

```sh
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://lunabaloona.github.io/zellij-deb/zellij-deb.gpg | sudo tee /etc/apt/keyrings/zellij-deb.gpg >/dev/null
curl -fsSL https://lunabaloona.github.io/zellij-deb/zellij-deb.sources | sudo tee /etc/apt/sources.list.d/zellij-deb.sources >/dev/null
sudo apt update
sudo apt install zellij        # or: sudo apt install zellij-no-web
```

Signing key fingerprint:

```
A927 EE2C 6199 58BD B2C1  B473 6524 CD78 5EAE F548
```

Each package also includes bash, zsh and fish completions, a man page and the
desktop launcher for `zellij terminal`. The desktop libraries that the window
needs are listed as *Recommends*, so headless machines can skip them with
`--no-install-recommends`.

Every release is also attached to [GitHub Releases](https://github.com/LunaBaloona/zellij-deb/releases)
for manual download (`sudo apt install ./zellij_<version>_amd64.deb`).

## How it works

```
upstream release ──► build (4 jobs) ──► package ──► test ──► GitHub release ──► APT repo on Pages
 zellij-org/zellij    amd64/arm64 ×      cargo-deb    Debian 12/13,               apt-ftparchive,
 tag vX.Y.Z           full/no-web                     Ubuntu 22.04–26.04          signed with GPG
```

1. **`release.yml`** runs daily. If upstream has published a release that has
   no matching `vX.Y.Z-N` release here, it:
   - checks out the upstream tag and builds it the same way upstream builds its
     own Linux release assets (`cargo xtask ci cross <target>`): the default
     plugins are compiled to WebAssembly from source, then the binary is
     cross-compiled with `cargo-zigbuild` against glibc 2.17
   - packages each binary with [`cargo-deb`](https://github.com/kornelski/cargo-deb),
     using the metadata in [`packaging/cargo-deb.toml`](packaging/cargo-deb.toml)
   - installs the packages on Debian and Ubuntu containers (amd64 and arm64)
     and checks that they run and that `zellij-no-web` cleanly replaces `zellij`
   - publishes a GitHub release with the `.deb` files and `SHA256SUMS`
2. **`pages.yml`** rebuilds the APT repository from the newest
   releases (`KEEP_RELEASES`, default 5), signs it, tests it with
   `apt-get install` in a container, and deploys it to GitHub Pages.
3. A **keep-alive** job in `release.yml` pushes an empty commit when the
   repository has had no commits for 50 days, because GitHub disables
   scheduled workflows in public repositories after 60 quiet days.

Versions follow upstream with a Debian revision: upstream `0.46.1` becomes
`0.46.1-1`. Bumping the revision re-releases the same upstream version (for a
packaging fix).

## Repository layout

| Path | Purpose |
|---|---|
| `packaging/cargo-deb.toml` | Package metadata: names, dependencies, files to install, the `no-web` variant |
| `scripts/build-binary.sh` | Builds one binary from the upstream source |
| `scripts/prepare-manifest.sh` | Swaps upstream's cargo-deb metadata for ours |
| `scripts/package.sh` | Generates completions and the man page, runs `cargo deb` for every build |
| `scripts/build-apt-repo.sh` | Builds and signs the APT repository and landing page |
| `site/index.html` | Landing page template for GitHub Pages |
| `.github/workflows/` | `release.yml` (build, test, release) and `pages.yml` (APT repository) |

## Maintenance

### One-time setup

1. **Signing key secret:** *Settings → Secrets and variables → Actions → New repository secret*,
   name `APT_SIGNING_KEY`, value: the full contents of the ASCII-armoured private key
   (`-----BEGIN PGP PRIVATE KEY BLOCK-----` … `-----END PGP PRIVATE KEY BLOCK-----`).
2. **Pages:** *Settings → Pages → Build and deployment → Source:* **GitHub Actions**.
3. **First release:** *Actions → Build and release → Run workflow* (leave the fields empty
   for the latest upstream version).

### Common tasks

| Task | How |
|---|---|
| Build a specific upstream version | Run *Build and release* with `version` set, e.g. `0.46.1` |
| Re-release after a packaging fix | Run *Build and release* with `revision` set to the next number |
| Rebuild an existing release | Run *Build and release* with `force` ticked |
| Refresh the repository / landing page only | Run *APT repository* |
| Update pinned build tools | Edit the `env:` block at the top of `release.yml` |

### Rotating the signing key

Generate a new key, replace the `APT_SIGNING_KEY` secret, run *APT repository*,
and update the fingerprint here and in announcements. Users have to download
the new `zellij-deb.gpg` once. Keep the old key's revocation certificate in
case it is ever compromised.

### Testing the packaging locally

You need Rust and `cargo-deb` (`cargo install --locked cargo-deb`). The binaries
can come from a CI run (the `bin-*` artifacts) or, for a quick check of the
packaging alone, from upstream's `zellij-*-unknown-linux-gnu.tar.gz` release
assets, laid out as `bins/bin-<full|no-web>-<target>/zellij`:

```sh
git clone --depth 1 --branch v0.46.1 https://github.com/zellij-org/zellij.git upstream
scripts/package.sh upstream bins dist 1      # needs help2man, or set ZELLIJ_DEB_SKIP_MAN=1
dpkg-deb -I dist/zellij_0.46.1-1_amd64.deb
```

## Licence

The packaging in this repository is MIT-licensed (see [LICENSE](LICENSE)).
Zellij itself is MIT-licensed by the Zellij contributors; its licence ships in
every package as `/usr/share/doc/<package>/copyright`.
