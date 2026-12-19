#!/bin/bash
# Stop hook: check docs and focused Swift targets. Full tests, bundle and Vale stay
# with the full gate and CI. Unknown macq status text fails open to a skip.
set -eu
cd "$(dirname "$0")/.."
if [[ ${1:-} == --admitted ]]; then
  touch "$2"
  remaining=$(( $3 - $(date +%s) ))
  (( remaining > 0 )) || exit 124
  exec /usr/bin/timeout -k 3 "$remaining" scripts/check.sh --checks
elif [[ ${1:-} != --checks ]]; then
  exec /usr/bin/python3 - <<'PY'
import os, signal, subprocess, tempfile, time
from pathlib import Path

def skip():
    print("queue busy or hold active: gate skipped, run the full checks before merging")
    raise SystemExit(0)

macq = Path.home() / "macq/macq"
with tempfile.TemporaryDirectory() as tmp:
    started = Path(tmp) / "started"
    cmd = ["scripts/check.sh", "--admitted", str(started), str(int(time.time()) + 110)]
    try:
        status = subprocess.run([macq, "status"], capture_output=True, text=True, timeout=4)
    except (OSError, subprocess.TimeoutExpired):
        print("macq unavailable: gate skipped")
        raise SystemExit(0)
    if status.returncode or "hold:" in status.stdout or "macq status " not in status.stdout:
        skip()
    cmd = [macq, "run", "--project", "logijuice", "--class", "light",
           "--minutes", "2", "--label", "check", "--", "taskpolicy", "-b", *cmd]
    begin = time.monotonic()
    job = subprocess.Popen(cmd, start_new_session=True)
    while job.poll() is None:
        if not started.exists() and time.monotonic() - begin >= 50:
            os.killpg(job.pid, signal.SIGTERM)
            try:
                job.wait(timeout=2)
            except subprocess.TimeoutExpired:
                os.killpg(job.pid, signal.SIGKILL)
                job.wait()
            skip()
        time.sleep(.1)
    if job.returncode == 64:
        raise SystemExit(64)
    if job.returncode in (124, 137) or not started.exists():
        print("time limit or slot unavailable: gate skipped, run the full checks before merging")
        raise SystemExit(0)
    raise SystemExit(int(job.returncode != 0))
PY
fi
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
git_paths() { /usr/bin/git diff --name-only --no-renames "$@"; }
changed=$(git_paths HEAD) || { echo "Missing HEAD: gate skipped"; exit 0; }
staged=$(git_paths --cached)
if base=$(/usr/bin/git merge-base HEAD '@{upstream}' 2>/dev/null); then
  changed+=$'\n'$(git_paths "$base" HEAD)
fi
extra=$(/usr/bin/git ls-files --others --exclude-standard)
targets="" docs=()
while IFS= read -r file; do
  file=${file#"$PWD"/}
  case "${file#./}" in
    *.md) [[ ! -f "$file" ]] || docs+=("$file") ;;
    Sources/JuiceCore/*|Tests/JuiceCoreTests/*) targets+=" Core" ;;
    Sources/JuiceStore/*|Tests/JuiceStoreTests/*) targets+=" Store" ;;
    Sources/JuiceHID/*|Tests/JuiceHIDTests/*) targets+=" HID" ;;
    Sources/*CLI*/*|Tests/JuiceCLIKitTests/*) targets+=" CLIKit" ;;
    WidgetExtension/*) targets+=" Core Store" ;;
    App/*|Config/*|Package.swift) targets+=" Core Store HID" ;;
  esac
done < <(printf '%s\n' "$changed" "$staged" "$extra" "${CLAUDE_STOP_CHECK_FILES:-}" | sort -u)
if [[ -z $targets && ${#docs[@]} == 0 ]]; then echo "No matching changes: gate skipped"; exit 0; fi

failed=""
check() {
  local label=$1
  shift
  echo "Checking $label"
  "$@" || { [[ $? != 64 ]] || exit 64; failed+=" $label"; }
}
if (( ${#docs[@]} )); then
  common=$(/usr/bin/git rev-parse --path-format=absolute --git-common-dir)
  check docs vale --config "${common%/.git}/.vale.ini" "${docs[@]}"
fi
runner=(swift test -j 3)
if [[ -n ${CODEX_THREAD_ID:-} ]]; then runner=("$HOME/.codex/bin/codex-swift-test"); fi
for area in Core Store HID CLIKit; do
  if [[ " $targets " == *" $area "* ]]; then
    check "Juice${area}Tests" "${runner[@]}" --filter "Juice${area}Tests"
  fi
done
if [[ -n $failed ]]; then echo "Failed:$failed" >&2; exit 1; fi
echo "Checks passed"
