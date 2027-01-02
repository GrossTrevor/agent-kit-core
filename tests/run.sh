#!/usr/bin/env bash
# Every core test: each tests/test-*.sh, then shellcheck on every script when it's on PATH. A kit runs this after
# syncing the core (tools/sync-core.sh) and in its own checks. Prints node-test style totals.
# TEST_JOBS: how many test files run at once (default: the machine's core count; 1 runs them one after another, as
# before 0.4.0). Files that measure the machine itself run alone, after the rest (campaign core-0-4-0 D-5 A).
# TEST_JOBS_MACHINE: the limit for all suites of this user together (default: the core count). In a vendored copy a full
# pass is recorded and the same files are then skipped; CORE_TESTS_FORCE=1 runs them (core-suite-speed).
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
jobs=${TEST_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)}
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "TEST_JOBS must be a whole number from 1, not '$jobs'" >&2; exit 2; }
(( BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 3) )) || jobs=1  # wait -n is bash 4.3+
# Run alone: test-kit-rules.sh counts processes by the PID counter (R40), test-tools-check.sh times a probe, and the
# notifier test has a 10 s limit that a loaded machine misses (B-332).
alone=" tests/test-kit-rules.sh tests/test-tools-check.sh tests/test-hawthorne-notifier-hang-0-6-2.sh "
res=$(mktemp -d) || exit 2
ended=0
# tests/suite.sh isn't a locked file: an exit in it must not end the suite with 0.
trap 'rc=$?; rm -rf "$res"; if (( ! ended && ! rc )); then echo "tests/run.sh stopped before its end" >&2; rc=2; fi; exit "$rc"' EXIT
# shellcheck source=tests/suite.sh
if ! . tests/suite.sh || ! declare -F ts_dir ts_fingerprint ts_record_read ts_record_write ts_record_drop ts_order ts_times_write ts_slots_init ts_run >/dev/null; then
  echo "tests/suite.sh is missing or broken: nothing was run" >&2; exit 2
fi
ts_dir
ts_slots_init || { echo "${TS_WHY:-TEST_JOBS_MACHINE is no good}" >&2; exit 2; }
[[ "$TS_SHARED" == 1 ]] || echo "# own limit only: ${TS_WHY:-nothing is shared}"
running=0
spawn() {  # spawn <file|alone> <id> <cmd...>: runs it in a slot, at most $jobs at once; output, exit code and seconds go to $res/<id>
  # Without wait -n, jobs is 1, so a plain wait does the same.
  if (( running >= jobs )); then wait -n 2>/dev/null || wait; running=$((running - 1)); fi
  ts_run "$@" &
  running=$((running + 1))
}
finish() { wait; running=0; }
rc_of() { local rc; rc=$(cat "$res/$1.rc" 2>/dev/null) && [[ -n "$rc" ]] && echo "$rc" || echo 1; }  # no file: it died
# shellcheck disable=SC2034  # ended is read by the EXIT trap
totals() { echo "# tests $((pass + fail))"; echo "# pass $pass"; echo "# fail $fail"; ended=1; }

pass=0 fail=0
tests=(tests/test-*.sh)
vendored=0 checked=0 fp=""
if [[ -e MANIFEST ]]; then
  vendored=1
  if ts_fingerprint .; then fp=$TS_FP; fi
  # Every time, a skip too: it also compares core.lock, which the fingerprint doesn't cover.
  if out=$(tools/core-check.sh . 2>&1); then checked=1 pass=1; echo "ok - core-check"
  else fail=1; echo "not ok - core-check"; head -n 60 <<<"$out" | sed 's/^/    /'; fi
fi
if (( checked )) && [[ "${CORE_TESTS_FORCE:-}" != 1 && -n "$fp" ]] && ts_record_read "$fp" && [[ "$TS_REC_FILES" == "${#tests[@]}" ]]; then
  echo "# SKIPPED agent-kit-core $TS_REC_VERSION: these files passed in full at $TS_REC_WHEN ($TS_REC_FILES test files). CORE_TESTS_FORCE=1 runs them again."
  totals; exit 0
fi

ts_order "${tests[@]}"
# Only files of $tests run, each once. One that tests/suite.sh lost has no exit code, and so fails.
order=() queued=() extra=0
for t in ${TS_ORDER[@]+"${TS_ORDER[@]}"}; do
  for i in "${!tests[@]}"; do
    if [[ "${tests[i]}" == "$t" && -z "${queued[i]:-}" ]]; then queued[i]=1; order+=("$i"); continue 2; fi
  done
  extra=1
done
if (( extra )); then fail=$((fail + 1)); echo "not ok - tests/suite.sh gave a file to run twice, or one that isn't a test"; fi
for i in ${order[@]+"${order[@]}"}; do [[ "$alone" == *" ${tests[i]} "* ]] || spawn file "t$i" "${tests[i]}"; done
finish
for i in ${order[@]+"${order[@]}"}; do [[ "$alone" == *" ${tests[i]} "* ]] && { spawn alone "t$i" "${tests[i]}"; finish; }; done
for i in "${!tests[@]}"; do
  t=${tests[i]} out=$(cat "$res/t$i.out" 2>/dev/null) sec=$(cat "$res/t$i.sec" 2>/dev/null)
  if [[ "$sec" =~ ^[0-9]+$ ]]; then printf '%s\t%s\n' "$t" "$sec" >> "$res/times"; else sec="?"; fi
  if [[ "$(rc_of "t$i")" == 0 ]]; then pass=$((pass + 1)); echo "ok - $t ($(grep -E '^# tests' <<<"$out" | tail -n1 | sed 's/# //')) ($sec s)"
  else fail=$((fail + 1)); echo "not ok - $t ($sec s)"; grep -E -A12 '^not ok' <<<"$out" | head -n 60 | sed 's/^/    /'; tail -n 3 <<<"$out" | sed 's/^/    /'; fi
done
# Captured, not read through <( ), which hides a failure: a list that is cut short or empty would check nothing and be
# recorded as a pass. The shell lists the names itself, so that the listing's status counts as well as sort's. A
# pattern that matches nothing is passed over; a link that leads nowhere is listed, and shellcheck fails on it.
listed=1 scripts=()
list=$(for f in bin/* lib/*.sh lib/*/*.sh hooks/*.sh tests/*.sh tools/*.sh tests/mocks/*/kit/*.sh tests/mocks/*/bin/*; do
    [[ ! -e "$f" && ! -L "$f" ]] || printf '%s\n' "$f" || exit 1
  done | sort -u; [[ "${PIPESTATUS[*]}" == "0 0" ]]) || listed=0
# A glob gives no status when its folder can't be read or GLOBIGNORE filters it, so find has to name the same files.
if ! seen=$(for d in bin lib hooks tests tools; do [[ ! -e "$d" ]] || find "$d" ! -type d || exit 1; done |
    grep -E '^(bin/[^/.][^/]*|lib/([^/.][^/]*/)?[^/.][^/]*[.]sh|(hooks|tests|tools)/[^/.][^/]*[.]sh|tests/mocks/[^/.][^/]*/(kit/[^/.][^/]*[.]sh|bin/[^/.][^/]*))$' |
    sort -u; [[ "${PIPESTATUS[*]}" == "0 0 0" ]]) || [[ "$seen" != "$list" ]]; then listed=0; fi
[[ -z "$list" ]] || mapfile -t scripts <<<"$list"
(( ${#scripts[@]} )) || listed=0
linted=0
if command -v shellcheck >/dev/null; then
  # The same files and flags as one shellcheck call, in slices of at most 40: one call on a whole core took 2 GB (B-364).
  n=${#scripts[@]} per=$(( (${#scripts[@]} + jobs - 1) / jobs )) k=0
  (( per <= 40 )) || per=40
  for (( s = 0; s < n; s += per )); do spawn file "sc$k" shellcheck -x -S style "${scripts[@]:s:per}"; k=$((k + 1)); done
  finish
  scrc=0 scout=""
  for (( j = 0; j < k; j++ )); do
    [[ "$(rc_of "sc$j")" == 0 ]] || scrc=1
    scout+=$(cat "$res/sc$j.out" 2>/dev/null)$'\n'
  done
  (( listed )) || { scrc=1; scout+="the list of scripts couldn't be made, or is empty"; }
  if (( scrc == 0 )); then linted=1 pass=$((pass + 1)); echo "ok - shellcheck ($n files)"
  else fail=$((fail + 1)); echo "not ok - shellcheck"; printf "%s\n" "$scout" | head -n 60 | sed "s/^/    /"; fi
else
  echo "# shellcheck isn't on PATH: NOT RUN"
fi
if [[ -s "$res/times" ]]; then
  echo "# the slowest test files:"
  sort -t $'\t' -k2,2nr "$res/times" | head -n 10 | awk -F '\t' '{ printf "#   %s s  %s\n", $2, $1 }'
  ts_times_write "$res/times"
  [[ -z "$TS_TIMES" ]] || echo "# all times: $TS_TIMES"
fi
if (( vendored && checked && linted && fail == 0 )); then
  # Compared with the start: a test may have changed a file.
  if [[ -z "$fp" ]]; then echo "# not recorded: there is no fingerprint of this copy"
  elif ! ts_fingerprint . || [[ "$TS_FP" != "$fp" ]]; then echo "# not recorded: the files changed while the suite ran"
  elif ! ts_record_write "$fp" "$(cat VERSION)" "${#tests[@]}"; then echo "# not recorded: ${TS_WHY:-writing it failed}"; fi
# core-check failing alone keeps the record: it also compares core.lock, which says nothing about these contents.
elif (( fail > !checked )) && [[ -n "$fp" ]]; then
  ts_record_drop "$fp" || echo "# the record of an earlier pass of these files stays: ${TS_WHY:-removing it failed}"
fi
totals
(( fail == 0 ))
