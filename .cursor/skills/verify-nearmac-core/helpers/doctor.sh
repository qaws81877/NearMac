#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"
ensure_evidence_dir
resolve_swift

{
  echo "== doctor verify-nearmac-core =="
  echo "repo: ${repo_root}"
  echo "package: ${package_dir}"
  if [[ -z "${swift_bin}" ]]; then
    echo "swift: missing"
    exit 1
  fi
  echo "swift: ${swift_bin}"
  "${swift_bin}" --version

  if ! grep -q 'nearmac-scenario' "${package_dir}/Package.swift"; then
    echo "Package.swift is missing nearmac-scenario"
    exit 1
  fi

  cd "${package_dir}"
  "${swift_bin}" build --product nearmac-scenario
  echo "scenarios:"
  "${swift_bin}" run nearmac-scenario list
} | tee "${evidence_dir}/doctor.log"
