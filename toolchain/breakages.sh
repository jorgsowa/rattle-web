#!/bin/bash
# Plants one bug at a time in a copy of the project, and expects the build to refuse each where its patch says.
# Usage, in the build container: toolchain/breakages.sh CRATE [NAME]
set -euo pipefail

crate=$1
project=$(cd "$(dirname "$0")/.." && pwd)
work=${BREAKAGE_DIR:-/work/breakages}
logs=${LOG_DIR:-/work/logs}
failures=0

mkdir -p "$work" "$logs"
ln -sfn "$(cd "$project/../rattle" && pwd)" "$work/rattle"

rm -rf "$work/source"
mkdir "$work/source"
tar -C "$project" --exclude './bazel-*' --exclude './.git' -cf - . | tar -C "$work/source" -xf -
touch "$work/copied"

for patch in "$work/source/breakages/$crate"/${2:-*}.patch; do
    name=$(basename "$patch" .patch)
    goal=$(sed -n 's/^Refused at: //p' "$patch")
    log=$logs/breakage-$crate-$name.log
    rm -rf "$work/project"
    mkdir "$work/project"
    cp -a "$work/source/." "$work/project/"
    patch --quiet --strip=1 --directory="$work/project" < "$patch"

    status=0
    (cd "$work/project" && timeout "${BREAKAGE_SECONDS:-3600}" bazel build "//$crate") > "$log" 2>&1 || status=$?
    if [ -z "$goal" ]; then
        echo "UNCLEAR  $crate/$name: the patch names no goal"
        failures=$((failures + 1))
    elif [ "$status" -eq 0 ]; then
        echo "PROVED   $crate/$name: the contract is too weak"
        failures=$((failures + 1))
    elif [ "$status" -eq 124 ] || ! grep -qF -- "$goal" "$log"; then
        echo "UNCLEAR  $crate/$name: exit $status, and $goal isn't in $log"
        failures=$((failures + 1))
    else
        echo "REFUSED  $crate/$name at $goal"
        grep -E '^error|^    goal |^ERROR: .*(antt|rt):' "$log" | cut -c1-160 | head -4 | sed 's/^/             /'
    fi
done
exit "$((failures > 0))"
