#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
bash Tools/zstd.sh
testName=Fixtures
if [[ "${1:-}" == "--local" ]]; then testName=Verify; fi
swiftc -O -I .build/zstd-1.5.7/lib .build/zstd-1.5.7/lib/libzstd.a -parse-as-library Sources/History.swift Sources/Requests.swift "Tools/$testName.swift" -o .build/check
.build/check
if [[ "${1:-}" == "--all" ]]; then
  swiftc -j 6 -target arm64-apple-macos14.0 -D ORBIT_INTEGRATION_TEST -I .build/zstd-1.5.7/lib .build/zstd-1.5.7/lib/libzstd.a -parse-as-library Sources/*.swift Tools/ActivityTests.swift Tools/MergeTests.swift Tools/SummaryTests.swift -o .build/check-activity
  .build/check-activity
fi
