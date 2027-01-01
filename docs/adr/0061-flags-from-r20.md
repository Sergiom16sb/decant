# ADR-0061: the flags decant took from R20: `cache NAME`, `tab`, `doctor --json`, `info --json`, `install -v/-q`

Status: accepted, 2027-01-01 ([#107](https://github.com/Sergiom16sb/decant/issues/107); decided in [ADR-0059](0059-parity-unknowns-decided.md); [PARITY](../PARITY.md) C05, C43, C49, C65, C67).

## Context

[R20](https://github.com/Sergiom16sb/decant/issues/107) gathered the flags of Homebrew's commands that decant was missing. The owner decided (ADR-0059) to do five of them: `install -v/-q`, `doctor --json`, `info --json`, `tab`, `cache NAME`. The rest of the list is still to be decided, except the rows ADR-0059 marks **won't**.

## Decision

- **`cache [NAME...]`.** With no name, the cache directory as before. With names, one line per name: the file of the store the formula's record is kept in, whether or not it is there (Homebrew's `--cache FORMULA` prints the bottle it downloads; decant keeps no download after it is in the store). A name that is not a formula name is refused with exit 2 before anything is printed; aliases are not looked up (no network in `cache`).
- **`tab --installed-on-request|--no-installed-on-request NAME...`.** Sets the ledger's `reason` of every installed version of each named formula to `direct` or `dependency`. That is the column `autoremove` and `leaves` read; Homebrew edits the `installed_on_request` field of the receipt, which is the same bit. Nothing is printed when it works. A name that is not installed fails before anything changes. At least one of the two flags is required; both together is a conflict.
- **`doctor --json`.** `{"findings": [{"check": NAME, "message": TEXT}, ...]}`: one entry for each line `doctor` would print, in the order it prints them, with the name of the check that said it (`check_ledger`, `check_loader_link`, `check_dependencies`, or the name of the advice check: `check_for_broken_symlinks`, `check_missing_deps`, `check_for_unlinked_but_not_keg_only`, `check_for_stray_files`, `check_user_path`, `check_sandbox`). `{"findings": []}` when there is nothing to say. The exit status is the one of `doctor` without `--json` (1 when something was found). `--json` conflicts with `--fix` (a repair is not a report) and with `--list-checks`. Homebrew's hidden `--json` also prints a support `tier` that decant does not have. `run_advice` keeps its old signature for the callers that only need the text; `advice_of` is the same function with the check name.
- **`info --json[v1|v2] NAME...`.** A document of decant's own: `{"formulae": [...], "casks": []}` (no casks). Per formula: `name`, `desc`, `homepage`, `license`, `versions.stable`, `aliases`, `keg_only`, `dependencies` (on this host), `installed` (one object per keg: `version`, `linked`, `keg_only`, `installed_on_request`). Those names mean what they mean in Homebrew's `--json=v2`. Homebrew's document also carries what comes from the formula's Ruby or from the bottles (options, urls, bottle hashes, caveats, analytics); decant does not have those and does not print them. `--json`, `--json=v1` and `--json=v2` print the same document; another value is a usage error. Text fields go through `json_quote`: the record is untrusted bytes.
- **`install -v/--verbose` and `-q/--quiet`.** `-v` adds one line per bottle whose archive matched its digest: `verified NAME VERSION: sha256 HEX` (the verification step; `--verify-attestations` still decides whether attestations are checked). `-q` drops the report: the `installed`/`is already installed` lines, the notes, the post-install lines, the timing line and the `cleanup:` lines; failures, the keg-only note and caveats stay. Both together is a conflict. Neither changes what is installed. `--debug` remains **won't** (it opens Homebrew's Ruby debugger, ADR-0002).
- No new install option in `decant.app`: verbosity is presentation, kept in `decant.cli`. The only change in `decant.app` is `InstallReport.verified`, filled in `keg_step`.

## What differs from Homebrew

- Homebrew's `tab` accepts a missing marking flag (prints the receipt); decant requires one and does not print.
- Homebrew's `cache FORMULA` prints the download path of the bottle; decant prints the store file of the formula's record, which is the only file it keeps per formula.
- Homebrew's `info --json=v1` is formula-only and `v2` adds casks; decant prints the same document for both because it has no casks.
- Homebrew's `doctor --json` includes `tier`.

## Tests

`app/cli/args_tests.blood` (`cache NAME`, `tab` flags and conflicts, `doctor --json` and its conflicts, `info --json`/`=v1`/`=v2` and a bad value, `install -v/-q` and the conflict), `app/app/tab_tests.blood` (`tab` changes `reason` and `autoremove` acts on it; a name that is not installed fails before anything changes), `app/app/checks_tests.blood` (`advice_of` keeps the check name), `app/app/render_tests.blood` (`doctor_json`: empty, two entries, quotes and newlines escaped), `app/app/readonly_tests.blood` (`info_json`: installed and not, two formulae, quotes and control bytes), `app/app/install_flags_tests.blood` (`InstallReport.verified` names each bottle and its digest).

**Seen live (2027-01-01, binary built from this change, prefix `/tmp/dr`).** `cache jq wget` prints `/tmp/dr/cache/formula/jq.json` and `.../wget.json` (exit 0); `cache 'bad name'` is refused with exit 2. `tab --installed-on-request jq` on an empty prefix says `jq is not installed` (exit 2); `tab jq` without a marking flag is a usage error (exit 2). `doctor --json` prints one `{check, message}` finding (`check_user_path`, the missing `/tmp/dr/bin` in `PATH`) and exits 1; `doctor --json --fix` is refused as a conflict. `info --json jq` fetched the formula API and printed the document with `jq` 1.8.2 and its dependency `oniguruma`; `install -v -q` and `info --json=v3` are usage errors (exit 2).

**Not checked:** `install -q` and `install -v` on a real install (the report lines and the digest line are covered by unit tests with the in-memory registry); `info --json` on an installed formula by the binary; macOS.
