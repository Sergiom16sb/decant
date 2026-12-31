# Security policy

decant installs other people's binaries with the owner's rights, so a flaw in it is a flaw in everything it installs. The threat model, the
checklist and the residual risks are in [docs/SECURITY.md](docs/SECURITY.md); the list of what would have to change before anyone relies on
it is in [docs/PRODUCTION.md](docs/PRODUCTION.md).

## Supported versions

decant is pre-1.0. Only the latest release (0.1.x) and the `main` branch are looked after. Each release archive has a build-provenance attestation (`gh attestation verify`, see the README); the macOS binary is not signed or notarized.

## Do not rely on it yet

decant is written in Blood 0.0.x, whose `pkg/tls` and `std.crypto` are not audited (docs/SECURITY.md section 2). The digest of a bottle and the
bottle itself travel over connections of the same kind, so a break in TLS lets an attacker change both. Use decant in a throwaway prefix
(`--prefix`), not for installs that matter.

## Reporting a vulnerability

Please do not open a public issue for a vulnerability. Use GitHub's private reporting: **Security > Report a vulnerability** on this repository.
Say what you did, what you expected and what happened, and the versions of decant and of the Blood toolchain (`blood --version`).
You can expect an answer within a week. Reports about Homebrew's formulae or bottles belong to Homebrew; reports about Blood belong to
[anomalyco/blood](https://github.com/anomalyco/blood).
