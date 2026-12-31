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

## Is the fix already in the release? (`fixed_in_release?`)

OSV.dev answers a `GIT` query by tag with the advisories whose ranges it computes to contain the tag; it also lists, in the record's `affected[].versions`, the tags it found affected. Homebrew then drops an advisory that is closed **by commits only** when GitHub says the fix commit is in the release (`scanner.rb:244`), and keeps one whose record lists the tag. decant does the same (`fixed_in_release`, `app/app/vulns.blood`), on GitHub repositories only:

- the advisory must be closed by GIT ranges alone: every range of every entry a GIT range of this repository with exactly one `introduced` and `fixed` events that are full commit hashes (`git_fix_commits`); a record that also has a SemVer range is judged by the SemVer rules, not by commits;
- the release's tag: the one in the source URL or the spec; otherwise the **one** of `<version>`, `v<version>`, `n<version>` and `<name>-<version>` that is a tag of the repository (`release_tag`), whose tags are read from the ref advertisement (`GET <repo>.git/info/refs?service=git-upload-pack`, what `git ls-remote` shows; it needs neither `git` nor an API quota). A version that is not a tag (`1.11.1` for `libssh2-1.11.1`) has no other way to be compared;
- a record that lists the version, the tag or the release tag among its `versions` is kept (OSV.dev says it is affected);
- for each range, one of its fixes must be in the tag, by `GET api.github.com/repos/OWNER/NAME/compare/FIX...TAG`: status `ahead` or `identical` means included. Each comparison is made once per run. A refusal of the API (403, 429, 401: the unauthenticated limit is 60 an hour) **stops all later checks** with a note on stderr, and the advisories stay open; any other failure (an unknown tag or commit) only leaves that one open;
- `DECANT_GITHUB_TOKEN` is sent to `api.github.com` as a bearer credential and nowhere else (it is opt-in: a `GITHUB_TOKEN` in the environment is not taken); `DECANT_NO_GITHUB_API=1` turns the checks off (Homebrew's `HOMEBREW_NO_GITHUB_API`).

**What was seen live (2026-12-30).** `libssh2` 1.11.1 (tag `libssh2-1.11.1`, inferred from the version): 15 advisories, none dropped. That is right: for the ones I compared by hand (`OSV-2022-24`, `OSV-2025-90`, `CVE-2026-55199`) GitHub says the tag is *behind* the fix commit, and OSV.dev lists `libssh2-1.11.1` in their `versions`. Over 26 findings in 20 installed formulae the result with the check on and off was the same. **I have not seen the check remove anything on real data**; its drop path is covered by the tests (a fake GitHub), not by an observation. An earlier version of this ADR, the README and PR #71 said that `libssh2` showed false positives of this kind; that was a guess I had not checked, and it was wrong.

## Not done

- `--fix-available`, `--no-fix-available`, `--fix-type`; `--no-ignore-patches` and the patches that resolve an advisory (decant has no formula patch data: `patched` is empty and nothing is ignored); `--brewfile`; `upgrade --vulnerable` ([#18](https://github.com/Sergiom16sb/decant/issues/18)); the advisory overrides, Repology and CPAN matching, and registry packages (PyPI, npm, crates.io) of Homebrew's matcher; `-s` and `-m` short forms of the flags with values.
- The release-tag inference does not require, as Homebrew's does, that the source archive's name carries the version, or use the spec's `revision`.
- A formula whose source is not on a known forge is `skipped`, and counts as incomplete in `--json`; the fix check is for GitHub repositories only.
