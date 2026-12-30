#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
for test in Domain Backup Metadata; do
  sources=(OldTime/Domain.swift)
  case "$test" in
    Backup) sources+=(OldTime/Backup.swift) ;;
    Metadata) sources+=(OldTime/PhotoMetadata.swift) ;;
  esac
  xcrun swiftc -O "${sources[@]}" "Tests/${test}Checks.swift" -o ".build/$test-checks"
  ".build/$test-checks"
done
