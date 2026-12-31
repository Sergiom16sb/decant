# ADR-0051: `upgrade --vulnerable [--severity=S]`

Status: accepted, 2026-12-31 ([#16](https://github.com/Sergiom16sb/decant/issues/16) done-when, [#18](https://github.com/Sergiom16sb/decant/issues/18); [PARITY](../PARITY.md) C32; follows [ADR-0035](0035-vulns.md)).

## Context

`brew upgrade --vulnerable` "only selects outdated formulae with open vulnerabilities from OSV.dev; stops if any candidate cannot be reliably scanned; dependencies and dependants may also be upgraded; the available version is not guaranteed to fix every finding" (`cmd/upgrade.rb:70`), with `--severity=` to set the floor. decant has the scan (`vulns`, ADR-0035) and the outdated list.

## Decision

`decant upgrade --vulnerable [--severity=low|medium|high|critical] [NAME...]`:

1. the candidates are the outdated formulae (the ones named, or all), as `outdated` lists them;
2. they are scanned with the `vulns` machinery, which asks OSV.dev about the **installed** version (repository and tag from the keg's SBOM or the current formula record, from the signed index), with `--severity` as the floor;
3. if any candidate could not be scanned (no source URL OSV.dev can be asked about, or an installed version that the formula record does not describe), the command says which, fails with status 1 and changes nothing;
4. otherwise it prints `vulnerable and outdated: A, B` and upgrades exactly those, with the usual gate, pins and post-install steps (`-n` and `--no-post-install` apply); none chosen: `nothing to upgrade`, status 0.

`--severity` without `--vulnerable` is a usage error, as `depends_on` makes it in Homebrew. The scan needs the signed index and OSV.dev, so the command needs the network even when nothing is outdated and nothing is asked of OSV.dev then (no candidate, no query: tested).

## What differs from Homebrew, and what is not done

- A pinned formula that is vulnerable and outdated is chosen and then held back by the upgrade, as always (`Not upgrading N pinned packages`).
- `--vulnerable` does not check fixes with GitHub unless the environment says so (the `check_fixes` of `vulns`: `DECANT_GITHUB_TOKEN`, `DECANT_NO_GITHUB_API`), as in `vulns`.
- The upgrade takes the version the formula API serves, which may not fix the advisory; decant says nothing more about it than Homebrew.

## Tests

`app/vulns_tests.blood`: only outdated formulae are looked up (the current one is not asked about), a named advisory selects its formula, two outdated formulae with one advisory give one, nothing outdated asks nothing, an unscannable candidate is reported in `skipped`; `cli/args_tests.blood`: the flags and their errors. Three mutations caught (scanning everything instead of the outdated, choosing every candidate, skipping the early return); a fourth (an extra `open.len() > 0` check) was dead code and I removed it.

**Seen live (2026-12-31).** Real binary on a prefix with a current `jq`: `upgrade --vulnerable` and `upgrade --vulnerable -n` print `nothing to upgrade`; `upgrade --severity=high` is refused.

**Not checked:** a real prefix with an outdated formula that has a real advisory: the selection and the upgrade after it are tested with fakes and not end to end, and the stop on an unscannable candidate (`serve_vulnerable`) is exercised only through the app function.
