# Automated checks

| File | Purpose |
|------|---------|
| `quick-checks.sh` | Scripts, overlays and FPGA simulations, in a few seconds. Also the pre-commit hook: `git config core.hooksPath .githooks` |
| `build-package.sh` | Builds the Debian package in a clean Debian 13 container |
| `test-driver.sh` | Installs the package in an emulated 32-bit Arm Debian 13 and builds the driver for a stock kernel |
| `rcn-ee-2025-archive-keyring.gpg` | BeagleBoard.org's package signing key (public) |

`.github/workflows/check.yml` runs them on every pull request, on `main`, and
once a month.

## The signing key

`apt` uses it to check that the kernel headers really come from BeagleBoard.org.
It holds public keys only, so it can verify signatures but not make them.

- **Owner:** Robert Nelson, "repos.rcn-ee.net 2025 Package Signing Key"
- **Fingerprint:** `4C63 E9B4 DB59 B2C3 A174  917E D59E 6DAE AE10 AE37`
- **Source:** `/usr/share/keyrings/` on a BeagleBone, from the `bbb.io-keyring`
  package, version 1.20250813.0

To check it yourself: `gpg --show-keys ci/rcn-ee-2025-archive-keyring.gpg`

If the driver checks start failing with a signature error, BeagleBoard.org may
have changed its key. Copy the new one from an up-to-date BeagleBone and compare
fingerprints before replacing this file.
