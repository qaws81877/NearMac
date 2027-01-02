#!/usr/bin/env bash
set -euo pipefail

skill_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repo_root="$(cd "${skill_root}/../../.." && pwd)"
package_dir="${repo_root}/Packages/NearMacCore"
evidence_dir="${NEARMAC_CORE_EVIDENCE_DIR:-/tmp/verify-nearmac-core-evidence}"
swift_bin="${SWIFT_BIN:-}"

resolve_swift() {
  if [[ -n "${swift_bin}" && -x "${swift_bin}" ]]; then
    return
  fi
  if command -v swift >/dev/null 2>&1; then
    swift_bin="$(command -v swift)"
    return
  fi
  if [[ -x /opt/swift/usr/bin/swift ]]; then
    swift_bin="/opt/swift/usr/bin/swift"
    return
  fi
  swift_bin=""
}

ensure_evidence_dir() {
  mkdir -p "${evidence_dir}"
}
