#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"
ensure_evidence_dir

install_linux_swift() {
  if [[ "$(uname -s)" != "Linux" ]]; then
    return
  fi
  resolve_swift
  if [[ -n "${swift_bin}" ]] && "${swift_bin}" --version | grep -q "Swift version 6.4.4"; then
    return
  fi

  sudo apt-get update
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
    binutils git gnupg2 libc6-dev libcurl4-openssl-dev libedit2 \
    libgcc-13-dev libncurses6 libpython3-dev libsqlite3-0 \
    libstdc++-13-dev libxml2-dev libz3-dev pkg-config tzdata \
    unzip zlib1g-dev

  curl -fL -o /tmp/swift-6.4.4-linux.tar.gz \
    https://download.swift.org/swift-6.4.4-release/ubuntu2404/swift-6.4.4-RELEASE/swift-6.4.4-RELEASE-ubuntu24.04.tar.gz
  sudo mkdir -p /opt/swift
  sudo tar -xzf /tmp/swift-6.4.4-linux.tar.gz -C /opt/swift --strip-components=1
  rm -f /tmp/swift-6.4.4-linux.tar.gz
  swift_bin="/opt/swift/usr/bin/swift"
}

install_linux_swift
resolve_swift
if [[ -z "${swift_bin}" ]]; then
  echo "swift not found. On macOS install Xcode or a Swift 6 toolchain." >&2
  exit 1
fi

export PATH="$(dirname "${swift_bin}"):${PATH}"
"${swift_bin}" --version | tee "${evidence_dir}/swift-version.txt"

cd "${package_dir}"
"${swift_bin}" build --product nearmac-scenario
"${swift_bin}" test | tee "${evidence_dir}/swift-test.log"

echo "launch ok: ${package_dir}"
