# ADR-0035: `vulns`, the installed kegs against OSV.dev

Status: accepted, 2026-12-30 ([#16](https://github.com/Sergiom16sb/decant/issues/16); [PARITY](../PARITY.md) C70, G09; roadmap R4).

## Context

`brew vulns` asks OSV.dev about every installed formula. Homebrew's code for it is 4 700 lines (`Library/Homebrew/vulns*`): the identification of the upstream project from the formula's source URL, a matcher with an advisory database, Repology, CPAN and overrides, the OSV client, CVSS and SemVer. The first cut here is the part that the default `brew vulns` runs: `Identify` + `Scanner` + `OSV.query_batch` + `Vulnerability` + `CVSS` + `Semver` (`vulns/scanner.rb`, `identify.rb`, `osv.rb`, `vulnerability.rb`, `cvss.rb`, `semver.rb`).

## Decision

`decant vulns [-d|--deps] [--severity=low|medium|high|critical] [--max-summary=N] [--list-skipped] [-j|--json] [NAME...]`:

- **What is asked.** For each installed formula (the named ones; all with none; with `--deps` also what they need) the key is a **repository and a tag**: `https://github.com/owner/name` (lower case, as OSV.dev indexes GitHub; Codeberg and the GitLab hosts of Homebrew's list, with subgroups) and the release tag of the source archive (`/archive/refs/tags/TAG.tar.gz`, `/releases/download/TAG/`, `/tarball/TAG`), else the spec's tag, else the stable version. One `POST https://api.osv.dev/v1/querybatch` for all (ecosystem `GIT`, 1 000 queries a batch, `next_page_token` followed, 100 pages at most), then `GET /v1/vulns/ID` for each distinct id, 8 at a time.
- **What is installed, not what is current.** The source of the keg comes from its `sbom.spdx.json` (the package `SPDXRef-Archive-NAME-src`: `downloadLocation` and `versionInfo`; bottles ship it). A keg without one is described by the formula record of the signed index ([ADR-0021](0021-signed-formula-index.md)) when that record is for the installed version; for another version the scan goes ahead on the record, and the formula is listed under `outdated_without_sbom` with a note and **status 1**, as Homebrew's `Homebrew.failed`.
- **Checked again here.** OSV.dev matches a tag to ranges its own way; `affects_version` keeps Homebrew's second look: it says no only when every `affected` entry can be judged (an explicit `versions` list or SemVer ranges) and none contains the tag; GIT ranges and anything not SemVer keep the match.
- **Severity** (`database_specific`, `ecosystem_specific` are the fallbacks): the best CVSS vector of the record that can be scored, and only v3.0 and v3.1 vectors can (a v4-only record is `UNKNOWN`, as in Homebrew); `--severity` keeps what is at or above, and an advisory with none is below any.
- **Output** is Homebrew's (text: count, skipped, each formula with its advisories, worst first, `Fixed in:`, total; `--json`: `findings`, `skipped_formulae`, `checked`, `complete`, `outdated_without_sbom`, `unscanned_formulae`, `patched` always empty). Status 1 when anything is open. Everything from the network goes through `printable`; request bodies are built with `json_quote`, and an advisory id has to be `[A-Za-z0-9._-]{1,64}` before it is put in a URL.
- **No cache, no state.** The index is the one `search` reads; nothing is written. A network failure or an answer of the wrong shape ends the scan (a scan that skipped a record would say "nothing found" about it).
- The network is a service (`decant.core.Osv`, live layer `OsvLive`), so the tests run against recorded answers.

## Not done, and what it costs

- **`fixed_in_release?`** (`scanner.rb:244`): Homebrew asks GitHub whether the fix commit of an OSS-Fuzz or GIT-range advisory is already in the release tag and drops it when it is. decant does not, so a formula may be reported for an advisory whose fix is in the version installed: **expect false positives where the advisory only lists fix commits** (seen on 2026-12-30 with `libssh2`'s OSV-2022-24, `Fixed in: <commit>`). A finding with `Fixed in: 2.0.0` against a lower version is reliable; one with only a commit hash needs a look.
- `--fix-available`, `--no-fix-available`, `--fix-type`; `--no-ignore-patches` and the patches that resolve an advisory (decant has no formula patch data: `patched` is empty and nothing is ignored); `--brewfile`; `upgrade --vulnerable` (the issue's third box; `decant vulns --json` is the input); the advisory overrides, Repology and CPAN matching, and registry packages (PyPI, npm, crates.io) of Homebrew's matcher; the tag inference by `git ls-remote`; `-s` and `-m` short forms of the flags with values.
- A formula whose source is not on a known forge is `skipped`, and counts as incomplete in `--json`.
