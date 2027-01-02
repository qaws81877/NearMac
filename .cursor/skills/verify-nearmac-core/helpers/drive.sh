#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"
ensure_evidence_dir
resolve_swift
if [[ -z "${swift_bin}" ]]; then
  echo "swift not found; run helpers/launch.sh first" >&2
  exit 1
fi
export PATH="$(dirname "${swift_bin}"):${PATH}"

cd "${package_dir}"
if [[ "${1:-}" == "--all" ]]; then
  "${swift_bin}" run nearmac-scenario run-all --evidence-dir "${evidence_dir}"
  exit $?
fi

scenario="${1:-}"
if [[ -z "${scenario}" ]]; then
  echo "usage: drive.sh <scenario>|--all" >&2
  exit 2
fi

"${swift_bin}" run nearmac-scenario run "${scenario}" --evidence "${evidence_dir}/${scenario}.json"
