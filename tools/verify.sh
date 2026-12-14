#!/bin/bash
# Runs the verification gates on a Mac. Only a run with Xcode 27 counts as
# verification; out/versions.txt records what was used.
#   tools/verify.sh "engine mac iphone ipad" ["testA testB"]
# The second argument limits UI tests while fixing something. A full run has none.
# Evidence goes to out/. Large raw results go to build/ and are not uploaded.
set -uo pipefail
platforms=$1
tests=${2:-}
mkdir -p out build/results
status=0
project=(-project AEGIS.xcodeproj -scheme AEGIS -derivedDataPath build/derived)
only=()
for t in $tests; do only+=("-only-testing:AEGISUITests/AEGISUITests/$t"); done

gate() { # name, log, command...
  local name=$1 log=out/$2
  shift 2
  "$@" > "$log" 2>&1
  local code=$?
  grep -aE "error:|warning: |^AUDIT|Test Case .*(passed|failed)|Executed|Test run with|\*\* " "$log" | sort -u | cut -c1-600
  if [ $code = 0 ]; then
    echo "PASS $name" | tee -a out/gates.txt
  else
    echo "FAIL $name (exit $code)" | tee -a out/gates.txt
    status=1
  fi
}

pick() { xcrun simctl list devices available | grep -E "$1" | head -1 | grep -oE "[0-9A-F-]{36}"; }

(sw_vers; xcodebuild -version; swift --version) > out/versions.txt 2>&1
cat out/versions.txt

if [[ $platforms == *engine* ]]; then
  gate "engine tests" engine-tests.log swift test
fi
if [[ $platforms == *mac* ]]; then
  gate "Mac build and UI tests" test-mac.log xcodebuild "${project[@]}" -destination platform=macOS \
    -resultBundlePath build/results/mac.xcresult CODE_SIGN_IDENTITY=- ${only[@]+"${only[@]}"} test
  python3 tools/export_photos.py mac
fi
if [[ $platforms == *iphone* || $platforms == *ipad* ]]; then
  # One build serves both simulators, for this Mac's processor only.
  gate "iOS build" build-ios.log xcodebuild "${project[@]}" -destination "id=$(pick '^ +iPhone 17 \(')" \
    CODE_SIGNING_ALLOWED=NO build-for-testing
  for d in iphone ipad; do
    [[ $platforms == *$d* ]] || continue
    if [ $d = iphone ]; then id=$(pick '^ +iPhone 17 \('); else id=$(pick '^ +iPad Air 11'); fi
    gate "$d UI tests" test-$d.log xcodebuild "${project[@]}" -destination "id=$id" \
      -resultBundlePath build/results/$d.xcresult CODE_SIGNING_ALLOWED=NO ${only[@]+"${only[@]}"} test-without-building
    python3 tools/export_photos.py $d
  done
fi
exit $status
