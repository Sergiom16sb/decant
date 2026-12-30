#!/usr/bin/env bash
# Install a list of real formulae, one after the other, into ONE prefix on disk, and look at what each one left:
# did the install finish, do its programs start, and does every ELF file (Mach-O on macOS) find its libraries. Meant
# for a bare container or a CI runner (it downloads and runs hundreds of bottles): the `batch-arm` and `batch-mac`
# jobs of ci.yml run it on a commit whose message has `[batch]`, with .github/batch-formulae.txt.
#   usage: batch.sh PATH_TO_DECANT LIST OUTDIR       LIST: one formula name per line
# The list is chosen for x86_64 Linux. A formula that has no bottle for the host (decant says "has no bottle for this
# machine", also when a dependency lacks one) is `SKIP`, "no bottle for this host": it is not a failure. Installs, skips,
# failures and names left unprocessed (the prefix reached MAX_MB) are counted apart in OUTDIR/summary.txt.
#   env:   BATCH_PREFIX (default /var/tmp/db: 11 bytes, on disk, not on a tmpfs), LIMIT (seconds per install, 900),
#          MAX_MB (stop when the prefix is larger, 40000), BATCH_ONLY (`install` or `check`: do one half),
#          BATCH_LDD (the command that lists a file's libraries, default `ldd`; on a machine older than the bottles
#          `ldd` uses the machine's loader and reports every glibc version as missing: use "<prefix>/lib/ld.so --list"),
#          BATCH_NOBWRAP=1 (always on macOS, which has no bubblewrap: the programs run unsandboxed, with a cleared
#          environment, so use it on a throwaway machine; run the programs directly: inside a container that has no network for the check, and the
#          prefix mounted read-only, because the programs of the formulae are run and some of them delete files)
# Run it in a bare container (ubuntu:24.04, ubuntu:22.04), not on your own machine: a machine that has the libraries
# of the formulae hides a bottle that lacks them (the system `libssl` let `curl` start without the one in the prefix).
# Programs and `ldd` run in bubblewrap: no network, no home, /usr and the prefix read-only. decant runs with a
# cleared environment and a home of its own under OUTDIR. Results: OUTDIR/results.tsv, one log per formula under
# OUTDIR/logs. Columns: formula, install (ok|FAIL), programs (ok|LOADFAIL|CRASH|none), ldd (ok|MISSING|none), detail.
set -uo pipefail
decant=$1 list=$2 out=$3
prefix=${BATCH_PREFIX:-/var/tmp/db}
limit=${LIMIT:-900}
max_mb=${MAX_MB:-40000}
lddcmd=${BATCH_LDD:-ldd}
mkdir -p "$out/logs" "$out/home" "$out/tmp" "$out/proghome"
darwin=0; [ "$(uname -s)" = Darwin ] && { darwin=1; BATCH_NOBWRAP=1; }

# a command with a time limit, on a machine with or without `timeout`
limited() { local s=$1; shift; if command -v timeout >/dev/null; then timeout "$s" "$@"; else perl -e 'alarm shift; exec @ARGV' "$s" "$@"; fi; }

dec() { limited "$limit" env -i PATH=/usr/bin:/bin HOME="$out/home" TMPDIR="$out/tmp" nice -n 10 "$decant" --prefix "$prefix" "$@" </dev/null; }

sandbox() {
  # the working directory is a scratch one, never the prefix or a parent of it: `imake`'s `cleanlinks` removes the
  # dangling links of the tree it is started in, and did so to this prefix once
  # no sandbox, so HOME is a directory of ours that exists and is writable: `pwsh` creates its directories under $HOME
  # and ends with SIGABRT (an unhandled IOException, "Read-only file system: '/nonexistent'") when it cannot, with
  # Homebrew's own install of the same bottle too (docs/COVERAGE.md). Under bubblewrap `/` is a tmpfs, where it can.
  if [ -n "${BATCH_NOBWRAP:-}" ]; then (cd "$out/tmp" && limited 20 env -i PATH="$prefix/bin:/usr/bin:/bin" HOME="$out/proghome" "$@"); return; fi
  limited 20 bwrap --chdir /tmp --unshare-all --die-with-parent --new-session --clearenv \
    --ro-bind /usr /usr --symlink usr/lib /lib --symlink usr/lib64 /lib64 --symlink usr/bin /bin \
    --ro-bind "$prefix" "$prefix" --proc /proc --dev /dev --tmpfs /tmp \
    --setenv PATH "$prefix/bin:/usr/bin" --setenv HOME /nonexistent "$@"
}

loaderr='error while loading shared libraries|cannot open shared object|GLIBC_[0-9.]+. not found|GLIBCXX_|CXXABI_|symbol lookup error|undefined symbol|bad interpreter|cannot execute binary|Exec format error|dyld\[[0-9]+\]: (Library not loaded|Symbol not found|missing)'

# the programs of a keg: its bin and sbin, at most 6 (executable by anyone: `-perm /111` is not understood on macOS)
programs() { for d in "$1/bin" "$1/sbin"; do [ -d "$d" ] && find "$d" -maxdepth 1 \( -type f -o -type l \) \( -perm -100 -o -perm -010 -o -perm -001 \) 2>/dev/null; done | sort | head -6; }

# "ok", "LOADFAIL", "CRASH" or "none", a tab, and the first line of the evidence
run_programs() {
  local keg=$1 p a seen=0 text rc
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    for a in --version -V --help; do
      sandbox "$p" $a >"$out/tmp/run.txt" 2>&1 </dev/null; rc=$?
      text=$(head -c 4000 "$out/tmp/run.txt")
      if grep -Eq "$loaderr" <<<"$text"; then printf 'LOADFAIL\t%s %s: %s\n' "$(basename "$p")" "$a" "$(grep -Em1 "$loaderr" <<<"$text" | cut -c1-300)"; return; fi
      # 143 is the program ended by our time limit (SIGTERM), 142 the same with `perl alarm` where there is no `timeout`,
      # 129 is git's exit code for a usage error (`git-receive-pack --version`), not a SIGHUP
      if [ "$rc" -ge 130 ] && [ "$rc" -le 159 ] && [ "$rc" -ne 143 ] && [ "$rc" -ne 142 ]; then printf 'CRASH\t%s %s: signal %s\n' "$(basename "$p")" "$a" "$((rc - 128))"; return; fi
      if [ "$rc" -eq 0 ]; then seen=1; break; fi
    done
  done < <(programs "$keg")
  if [ "$seen" = 1 ]; then printf 'ok\t-\n'; else printf 'none\t-\n'; fi
}

# "ok", "MISSING" or "none": every ELF file of the keg (at most 400) goes through `ldd`
run_ldd() {
  local keg=$1 f n=0 miss="" bad=0 text
  while IFS= read -r -d '' f; do
    [ "$(head -c4 "$f" 2>/dev/null | od -An -c | tr -d ' ')" = '177ELF' ] || continue
    # only programs and shared objects (ET_EXEC, ET_DYN): an object file (`crtbegin.o`, `python.o`) cannot be loaded
    case "$(od -An -tu1 -j16 -N1 "$f" 2>/dev/null | tr -d ' ')" in 2|3) ;; *) continue;; esac
    n=$((n + 1)); [ "$n" -gt 400 ] && break
    text=$(sandbox $lddcmd "$f" 2>&1 </dev/null | grep -E 'not found|cannot open shared object|error while loading' | head -2 | tr -s ' \t' ' ' | tr '\n' ';')
    if [ -n "$text" ]; then bad=$((bad + 1)); [ -z "$miss" ] && miss="${f#"$keg"/}: $text"; fi
  done < <(find "$keg" -type f \( -perm -100 -o -perm -010 -o -perm -001 -o -name '*.so*' \) -print0 2>/dev/null)
  if [ "$bad" -gt 0 ]; then printf 'MISSING\t%s\n' "$bad of $n ELF files; first $miss" | cut -c1-260; elif [ "$n" -gt 0 ]; then printf 'ok\t-\n'; else printf 'none\t-\n'; fi
}

# macOS: "ok", "MISSING" or "none". Every Mach-O file of the keg (at most 400): each dependency that is an absolute path
# outside /usr/lib and /System must exist, a `@rpath/` or `@loader_path/` one must be found next to the file or in
# the prefix's lib or in the keg's own tree, and `codesign --verify --strict` must pass unless the bottle's own copy in
# the store fails it too (a fault of the bottle, not of the rewrite).
run_macho() {
  local keg=$1 f n=0 bad=0 miss="" text dep base rel orig
  while IFS= read -r -d '' f; do
    [ "$(od -An -tx1 -N4 "$f" 2>/dev/null | tr -d ' ')" = cffaedfe ] || continue
    n=$((n + 1)); [ "$n" -gt 400 ] && break
    text=""
    while IFS= read -r dep; do
      case "$dep" in
        /usr/lib/*|/System/*|@rpath/libswift_*|"") ;;  # the Swift runtime of the system is in the dyld shared cache
        /*) [ -e "$dep" ] || text="$text $dep;";;
        @rpath/*|@loader_path/*|@executable_path/*)
          base=${dep##*/}
          [ -n "$(find "$keg" "$prefix/lib" "$prefix/opt" -name "$base" -print -quit 2>/dev/null)" ] || text="$text $dep;";;
      esac
    done < <(otool -L "$f" 2>/dev/null | tail -n +2 | awk '{print $1}')
    if [ -z "$text" ] && ! codesign --verify --strict "$f" >/dev/null 2>&1; then
      rel=${f#"$prefix"/Cellar/}; orig=$(ls "$prefix"/store/*/"$rel" 2>/dev/null | head -1)
      if [ -z "$orig" ] || codesign --verify --strict "$orig" >/dev/null 2>&1; then text=" bad code signature"; fi
    fi
    if [ -n "$text" ]; then bad=$((bad + 1)); [ -z "$miss" ] && miss="${f#"$keg"/}:$text"; fi
  done < <(find "$keg" -type f -print0 2>/dev/null)
  if [ "$bad" -gt 0 ]; then printf 'MISSING\t%s\n' "$bad of $n Mach-O files; first $miss" | cut -c1-260; elif [ "$n" -gt 0 ]; then printf 'ok\t-\n'; else printf 'none\t-\n'; fi
}

# phase 1: install each formula; install.tsv has formula, ok|SKIP|FAIL|NOTRUN, why
do_install() {
  : > "$out/install.tsv"
  local count=0 f rc why st mb stopped=0
  while read -r f; do
    [ -n "$f" ] || continue
    if [ "$stopped" = 1 ]; then printf '%s\tNOTRUN\tprefix over %s MB before this one\n' "$f" "$max_mb" >> "$out/install.tsv"; continue; fi
    count=$((count + 1))
    # the exit status of the program, not of a pipe
    rc=0; dec install "$f" > "$out/logs/$f.log" 2>&1 || rc=$?
    st=ok; why="-"
    if [ "$rc" -ne 0 ]; then
      st=FAIL
      why=$(grep -v -e '^decant: time:' -e 'is keg-only' "$out/logs/$f.log" | tail -1 | cut -c1-200)
      [ "$rc" -eq 124 ] && why="timed out after ${limit}s"
      if grep -q 'has no bottle for this machine' "$out/logs/$f.log"; then
        st=SKIP; why="no bottle for this host: $(grep -m1 'has no bottle for this machine' "$out/logs/$f.log" | sed 's/^decant: //' | cut -c1-150)"
      fi
    fi
    printf '%s\t%s\t%s\n' "$f" "$st" "$why" | tee -a "$out/install.tsv"
    if [ $((count % 20)) -eq 0 ]; then
      mb=$(du -sm "$prefix" | cut -f1)
      echo "== $count formulae, prefix $mb MB" >&2
      if [ "$mb" -gt "$max_mb" ]; then echo "== prefix over ${max_mb} MB, stopping" >&2; stopped=1; fi
    fi
  done < "$list"
}

# phase 2: what the installed ones left; results.tsv has formula, install, programs, ldd, detail
do_check() {
  : > "$out/results.tsv"
  local f st why keg pstat pdetail lstat ldetail t0
  while IFS=$'\t' read -r f st why; do
    if [ "$st" != ok ]; then printf '%s\t%s\t-\t-\t%s\n' "$f" "$st" "$why" | tee -a "$out/results.tsv"; continue; fi
    t0=$(date +%s)
    keg=$(ls -d "$prefix/Cellar/$f"/*/ 2>/dev/null | head -1); keg=${keg%/}
    if [ -z "$keg" ]; then printf '%s\tok\t-\t-\tno keg directory\n' "$f" >> "$out/results.tsv"; continue; fi
    IFS=$'\t' read -r pstat pdetail < <(run_programs "$keg")
    if [ "$darwin" = 1 ]; then IFS=$'\t' read -r lstat ldetail < <(run_macho "$keg"); else IFS=$'\t' read -r lstat ldetail < <(run_ldd "$keg"); fi
    printf '%s\tok\t%s\t%s\t%s | %s [%ss]\n' "$f" "$pstat" "$lstat" "$pdetail" "$ldetail" "$(( $(date +%s) - t0 ))" | tee -a "$out/results.tsv"
  done < "$out/install.tsv"
}

# the counts the CI jobs and docs/COVERAGE.md quote: installed, skipped (no bottle), failed, not run; then the checks
summary() {
  awk -F'\t' '{ n++; if ($2 == "ok") i++; else if ($2 == "SKIP") s++; else if ($2 == "NOTRUN") r++; else f++ }
    END { printf "of %d formulae: %d installed, %d skipped (no bottle for this host), %d failed, %d not run\n", n, i, s, f, r }' "$out/install.tsv"
}

# for each finding, what is at the path it names (a squeezed `a////b` is the build prefix's width kept by decant)
explain() {
  local f p
  grep -E $'\t(LOADFAIL|CRASH|MISSING)\t' "$out/results.tsv" 2>/dev/null | cut -f1,5 | while IFS=$'\t' read -r f d; do
    echo "== $f: $d"
    p=$(grep -oE "$prefix/[^ :;]+" <<<"$d" | head -1 | sed -E 's|/+|/|g')
    [ -n "$p" ] || continue
    ls -ld "$p" "$(dirname "$p")" 2>&1 | head -5
    [ -e "$p" ] && file "$p"
    [ "$darwin" = 1 ] && [ -e "$p" ] && codesign -vv "$p" 2>&1 | head -3
  done
}

only=${BATCH_ONLY:-}
[ "$only" = check ] || do_install
if [ "$only" != check ]; then
  echo "== doctor"; dec doctor 2>&1 | tail -20
  echo "== doctor --deps"; dec doctor --deps 2>&1 | tail -20
fi
[ "$only" = install ] && exit 0
summary | tee "$out/summary.txt"
do_check
echo "== findings, explained"
explain 2>&1 | tee "$out/explain.txt"
echo "== totals"
summary
awk -F'\t' '{ i[$2]++; p[$3]++; l[$4]++ } END { for (k in i) printf "install %s %d\n", k, i[k]; for (k in p) printf "programs %s %d\n", k, p[k]; for (k in l) printf "ldd %s %d\n", k, l[k] }' "$out/results.tsv" | sort
du -sh "$prefix" 2>/dev/null
