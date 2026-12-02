# Maintaining zellij-deb

Notes for the people who maintain this repository. For installing Zellij,
see the [README](README.md).

## Repository layout

| Path | Purpose |
|---|---|
| `packaging/cargo-deb.toml` | Package metadata: names, dependencies, files to install, the `no-web` variant |
| `scripts/build-binary.sh` | Builds one binary from the upstream source |
| `scripts/prepare-manifest.sh` | Swaps upstream's cargo-deb metadata for ours |
| `scripts/package.sh` | Generates completions and the man page, runs `cargo deb` for every build |
| `scripts/build-apt-repo.sh` | Builds and signs the APT repository and landing page |
| `site/index.html` | Landing page template for GitHub Pages |
| `.github/workflows/` | `release.yml` (build, test, release, keep-alive) and `pages.yml` (APT repository) |

## One-time setup

1. **Signing key secret:** *Settings → Secrets and variables → Actions*
   (`/settings/secrets/actions`), then **New repository secret**. Name it
   `APT_SIGNING_KEY` and paste the full ASCII-armoured private key
   (`-----BEGIN PGP PRIVATE KEY BLOCK-----` … `-----END PGP PRIVATE KEY BLOCK-----`).
2. **Pages:** *Settings → Pages → Build and deployment → Source:* **GitHub Actions**.
3. **First release:** *Actions → Build and release → Run workflow* (leave the
   fields empty for the latest upstream version).

## Common tasks

| Task | How |
|---|---|
| Build a specific upstream version | Run *Build and release* with `version` set, e.g. `0.46.1` |
| Re-release after a packaging fix | Run *Build and release* with `revision` set to the next number |
| Rebuild an existing release | Run *Build and release* with `force` ticked |
| Retry tests/release without recompiling | Run *Build and release* with `reuse_run_id` set to the earlier run's ID (the number in its URL, `/actions/runs/<id>`) |
| Refresh the repository / landing page only | Run *APT repository* |
| Change how many releases the APT repository keeps | Edit `KEEP_RELEASES` in `pages.yml` |
| Update pinned build tools | Edit the `env:` block at the top of `release.yml` |
| Re-enable the schedule if GitHub disabled it | *Actions → Build and release → Enable workflow* |

GitHub emails the repository owner when a run fails. Nothing is released
unless every test job passes.

## Signing key

Keep a backup of the private key and its revocation certificate somewhere
other than GitHub. The key has no expiry date.

To rotate it: generate a new key, replace the `APT_SIGNING_KEY` secret, run
*APT repository*, and update the fingerprint in the README. Users have to
download the new `zellij-deb.gpg` once. If the old key was compromised,
publish its revocation certificate.

## Testing the packaging locally

You need Rust and `cargo-deb` (`cargo install --locked cargo-deb`). The
binaries can come from a CI run (the `bin-*` artifacts) or, for a quick check
of the packaging alone, from upstream's `zellij-*-unknown-linux-gnu.tar.gz`
release assets, laid out as `bins/bin-<full|no-web>-<target>/zellij`:

```sh
git clone --depth 1 --branch v0.46.1 https://github.com/zellij-org/zellij.git upstream
scripts/package.sh upstream bins dist 1      # needs help2man, or set ZELLIJ_DEB_SKIP_MAN=1
dpkg-deb -I dist/zellij_0.46.1-1_amd64.deb
```
