#!/usr/bin/env bash
# release-check runs its sync, and so the vendored suite, with CORE_TESTS_FORCE=1, whatever the caller had (core-suite-speed R8).
# The script runs in a scratch repo whose make-release and sync-core are stubs: no release is built and no suite runs.
# The sync stub exits 1, so every run ends there with FAIL sync-core.
set -uo pipefail
unset CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE KIT_ADAPTER HAWTHORNE_RUN KEEP
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# The script exports its own HOME and TMPDIR, so the stub gets the record's path written into it.
r="$WORK/repo"; seen="$WORK/seen"
mkdir -p "$r/tools" "$r/tests/mocks/web/kit" "$WORK/tmp"
cp "$CORE/tools/release-check.sh" "$r/tools/release-check.sh"
printf '9.9.9\n' > "$r/VERSION"
printf 'KIT_NAME=scratch-kit\n' > "$r/tests/mocks/web/kit/adapter.conf"
cat > "$r/tools/make-release.sh" <<'STUB'
#!/usr/bin/env bash
d=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/dist
mkdir -p "$d" && : > "$d/agent-kit-core-9.9.9.tar.gz" && : > "$d/agent-kit-core-9.9.9.tar.gz.sha256"
STUB
cat > "$r/tools/sync-core.sh" <<STUB
#!/usr/bin/env bash
# printenv is a child process, as the suite is: a variable that was set but not exported shows as unset.
{ printf 'sync %s %s\n' "\$(basename "\$1")" "\$2"; printf 'force=%s\n' "\$(printenv CORE_TESTS_FORCE || echo unset)"; } >> '$seen'
echo "stub sync reached"
exit 1
STUB
chmod 755 "$r/tools/"*.sh
new_git "$r"

check() {  # check <what the caller has> <env arguments...>
  local name=$1; shift
  rm -f "$seen"
  run env "$@" TMPDIR="$WORK/tmp" "$r/tools/release-check.sh"
  code "$name: the run ends at the stub's failure" 1
  has "$name: it is the sync step that failed" '^release-check: FAIL sync-core: exit 1 from '
  # Without this, a script that stopped before the sync would leave nothing to check.
  eq "$name: the sync stub ran once, on the release" "$(grep '^sync ' "$seen" 2>/dev/null)" "sync agent-kit-core-9.9.9.tar.gz --into"
  eq "$name: the sync gets CORE_TESTS_FORCE=1" "$(grep '^force=' "$seen" 2>/dev/null)" "force=1"
}

check "caller: unset" -u CORE_TESTS_FORCE
check "caller: empty" CORE_TESTS_FORCE=
check "caller: 0" CORE_TESTS_FORCE=0
check "caller: 1" CORE_TESTS_FORCE=1

finish
