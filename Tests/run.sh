#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
for test in Domain Backup Metadata Location PhotoIssue Removal Tour Filter; do
  sources=(OldTime/Domain.swift)
  case "$test" in
    Tour) sources+=(OldTime/MemoryTour.swift) ;;
    Filter) sources+=(OldTime/MemoryFilter.swift) ;;
    Removal) sources+=(OldTime/Removal.swift) ;;
    PhotoIssue) sources+=(OldTime/PhotoIssue.swift) ;;
    Location) sources+=(OldTime/CurrentLocation.swift) ;;
    Backup) sources+=(OldTime/Backup.swift) ;;
    Metadata) sources+=(OldTime/PhotoMetadata.swift) ;;
  esac
  xcrun swiftc -O "${sources[@]}" "Tests/${test}Checks.swift" -o ".build/$test-checks"
  ".build/$test-checks"
done
