#!/usr/bin/env bash
# Copyright (c) 2026, Circle Internet Group, Inc. All rights reserved.
#
# SPDX-License-Identifier: Apache-2.0
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Install the dpm binary.
#
# dpm is published as a standalone OCI artifact in Digital Asset's public
# registry. This fetches it and installs it to ~/.dpm/bin. The compiler
# components are pinned per package in daml.yaml and installed by
# scripts/setup.sh.
set -euo pipefail

# 1.0.x tags resolve to the version they name; 1.1.x tags do not.
DPM_VERSION="1.0.22"
REGISTRY="europe-docker.pkg.dev"
REPOSITORY="da-images/public/components/dpm"

# Pinned per platform by digest. To refresh after bumping DPM_VERSION, for
# each platform below:
#
#   tok=$(curl -sSLf "https://${REGISTRY}/v2/token?scope=repository:${REPOSITORY}:pull&service=${REGISTRY}" \
#     | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])')
#   curl -sSLf -H "Authorization: Bearer $tok" \
#     -H 'Accept: application/vnd.oci.image.manifest.v1+json' \
#     "https://${REGISTRY}/v2/${REPOSITORY}/manifests/${DPM_VERSION}.<platform>" \
#     | python3 -c 'import json,sys; print(json.load(sys.stdin)["layers"][0]["digest"])'
digest_for() {
  case "$1" in
    darwin_arm64) echo "sha256:e1ace1e24c8efafd527bfd60ab545769742588ca73860d01da09b1bfd29b2220" ;;
    darwin_amd64) echo "sha256:5922b1d073511ec676f3adc98a93219c5582bc1c65bc6995f5199e2e0e6e8bff" ;;
    linux_amd64)  echo "sha256:116c47306d504e7f18bd0b7c7908b6e30c1c6b88ffde9f380507136a58400714" ;;
    linux_arm64)  echo "sha256:5e7f88607c0800b263d12ea05acdc0b8352a4fe89ce2ee5f3cf91c34c4e1e5c3" ;;
    *) return 1 ;;
  esac
}

DPM_HOME="${DPM_HOME:-${HOME}/.dpm}"
BIN_DIR="${DPM_HOME}/bin"
DPM_BIN="${BIN_DIR}/dpm"

case "$(uname -s)" in
  Darwin) os="darwin" ;;
  Linux)  os="linux" ;;
  *) echo "error: unsupported operating system $(uname -s)" >&2; exit 1 ;;
esac

case "$(uname -m)" in
  arm64|aarch64) arch="arm64" ;;
  x86_64|amd64)  arch="amd64" ;;
  *) echo "error: unsupported architecture $(uname -m)" >&2; exit 1 ;;
esac

platform="${os}_${arch}"

if ! expected_digest="$(digest_for "${platform}")"; then
  echo "error: no pinned dpm digest for ${platform}" >&2
  exit 1
fi

if [[ -x "${DPM_BIN}" ]]; then
  actual="sha256:$(shasum -a 256 "${DPM_BIN}" | cut -d' ' -f1)"
  if [[ "${actual}" == "${expected_digest}" ]]; then
    echo "dpm ${DPM_VERSION} already installed at ${DPM_BIN}"
    exit 0
  fi
  echo "replacing dpm at ${DPM_BIN} (digest ${actual} != pinned ${expected_digest})"
fi

# Staged inside the destination directory so the final mv is a
# same-filesystem rename.
mkdir -p "${BIN_DIR}"
tmp_dir="$(mktemp -d "${BIN_DIR}/.dpm-install.XXXXXX")"
trap 'rm -rf "${tmp_dir}"' EXIT

# Every request to the registry goes through here.
retry() {
  description=$1
  shift
  for attempt in 1 2 3; do
    if "$@"; then
      return 0
    fi
    if (( attempt == 3 )); then
      echo "error: ${description} failed after 3 attempts" >&2
      return 1
    fi
    echo "${description} failed, retrying (${attempt}/3)..." >&2
    sleep $(( attempt * 5 ))
  done
}

# The registry issues a bearer token without credentials for public
# repositories.
fetch_token() {
  curl -sSLf \
    "https://${REGISTRY}/v2/token?scope=repository:${REPOSITORY}:pull&service=${REGISTRY}" \
    -o "${tmp_dir}/token.json"
}

# Fetched by digest, not by tag.
fetch_blob() {
  curl -sSLf -H "Authorization: Bearer ${token}" \
    "https://${REGISTRY}/v2/${REPOSITORY}/blobs/${expected_digest}" \
    -o "${tmp_dir}/dpm"
}

retry "registry token request" fetch_token
token="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' \
  "${tmp_dir}/token.json")"

echo "Fetching dpm ${DPM_VERSION} (${platform}) from ${REGISTRY}..."
retry "dpm download" fetch_blob

actual_digest="sha256:$(shasum -a 256 "${tmp_dir}/dpm" | cut -d' ' -f1)"
if [[ "${actual_digest}" != "${expected_digest}" ]]; then
  echo "error: dpm digest mismatch" >&2
  echo "  expected: ${expected_digest}" >&2
  echo "  actual:   ${actual_digest}" >&2
  exit 1
fi

chmod +x "${tmp_dir}/dpm"
mv "${tmp_dir}/dpm" "${DPM_BIN}"

echo "Installed dpm ${DPM_VERSION} to ${DPM_BIN}"
if ! command -v dpm >/dev/null 2>&1; then
  echo "Add ${BIN_DIR} to your PATH."
fi
