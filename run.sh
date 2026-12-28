#!/bin/sh
# Writes results.txt. Needs koka 3.2.9 (KOKA=/path/to/koka) and python3.
set -eu
cd "$(dirname "$0")"
koka=${KOKA:-koka}
mkdir -p build

build_and_run() { # source, binary
  "$koka" -v0 -O2 -o "$2" "$1" >&2
  chmod +x "$2"
  "./$2"
}

build_and_run fork.kk build/fork >build/good.txt

# Planted bug: swap the two handler lines, so the sandbox is outside the fork handler.
sed '/^  with fork-credit(seed)$/{N;s/\(.*\)\n\(.*\)/\2\n\1/;}' fork.kk >build/planted.kk
if cmp -s fork.kk build/planted.kk; then echo "the bug was not planted" >&2; exit 1; fi
build_and_run build/planted.kk build/planted >build/planted.txt

python3 replay.py >build/python.txt

{
  echo "== fork handler against replay handler =="
  cat build/good.txt
  echo
  echo "== planted bug: sandbox handler outside the fork handler =="
  grep -E '^(executed|credits|forks)' build/planted.txt
  echo
  echo "== Python with explicit state copy =="
  # Same rewards, credits and fork step counts as Koka, line for line.
  sed -n 's/\(  steps: fork [0-9]*\), replay.*/\1/;/^seed \|^  steps/p' build/good.txt >build/koka-runs.txt
  if diff build/koka-runs.txt build/python.txt >&2; then
    echo "rewards, credits and fork steps identical to Koka: PASS"
  else
    echo "rewards, credits and fork steps identical to Koka: FAIL"
  fi
} >results.txt
cat results.txt

# Gates: the real program passes, and the tests catch the planted bug.
if grep -q FAIL build/good.txt; then echo "a check failed" >&2; exit 1; fi
grep -q '^credits identical to replay: FAIL' build/planted.txt
grep -q '^forks that saw only their own writes: FAIL' build/planted.txt
grep -q '^rewards, credits and fork steps identical to Koka: PASS' results.txt
