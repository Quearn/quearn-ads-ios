#!/bin/sh
# Runs the core checks without XCTest (Command Line Tools only have no XCTest). From packages/network-sdk/ios.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/quearn-core-checks"
cat > "${out}.main.swift" <<'SW'
import Foundation
@main struct Run { static func main() async throws {
    try await CoreChecks.all()
    if CoreChecks.failures.isEmpty { print("core checks: all passed"); exit(0) }
    print("FAILED: " + CoreChecks.failures.joined(separator: "\n  ")); exit(1)
} }
SW
swiftc -parse-as-library -enable-testing -o "$out" Sources/QuearnAdsCore/*.swift Tests/QuearnAdsCoreTests/CoreChecks.swift "${out}.main.swift"
"$out"
