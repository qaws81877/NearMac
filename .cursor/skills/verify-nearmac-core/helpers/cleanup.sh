#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

rm -f /tmp/nearmac-scenario-build.log
rm -f /tmp/swift-6.4.4-linux.tar.gz

echo "cleanup done; evidence preserved at ${evidence_dir}"
if [[ -d "${evidence_dir}" ]]; then
  ls -la "${evidence_dir}"
fi
