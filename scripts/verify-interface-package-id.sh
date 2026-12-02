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

# Verify that the published interface package still hashes to the committed
# package id. Integrators vet that id, so it must only change deliberately.
#
# To accept a change, rebuild and write the new id into PACKAGE_ID.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG_DIR="${ROOT_DIR}/circle-api-stablecoin-token-split-v1"
FROZEN_VERSION="0.1.0"
DAR="${PKG_DIR}/.daml/dist/circle-api-stablecoin-token-split-v1-${FROZEN_VERSION}.dar"
EXPECTED_FILE="${PKG_DIR}/PACKAGE_ID"

# Check the version before the DAR. A bumped daml.yaml builds a differently
# named DAR, so a stale ${FROZEN_VERSION} artifact left in .daml/dist would
# otherwise be inspected instead and pass.
declared="$(awk '/^version:/ { print $2; exit }' "${PKG_DIR}/daml.yaml")"
if [[ "${declared}" != "${FROZEN_VERSION}" ]]; then
  cat >&2 <<MSG
error: interface package version changed.
  expected: ${FROZEN_VERSION}
  actual:   ${declared}

Daml interfaces cannot be upgraded, and the version string is part of the
package hash, so a bump here moves the id that implementing templates are bound
to. To change the interface, ship circle-api-stablecoin-token-split-v2 instead.
MSG
  exit 1
fi

if [[ ! -f "${DAR}" ]]; then
  echo "error: ${DAR} not found; run 'make build' first" >&2
  exit 1
fi

actual="$(cd "${PKG_DIR}" && dpm damlc inspect-dar --json "${DAR}" \
  | python3 -c 'import json,sys; print(json.load(sys.stdin)["main_package_id"])')"
# Ignore the copyright header; the id is the single non-comment line.
expected="$(grep -v '^#' "${EXPECTED_FILE}" | tr -d '[:space:]')"

if [[ "${actual}" != "${expected}" ]]; then
  cat >&2 <<MSG
error: interface package id changed.
  expected: ${expected}
  actual:   ${actual}

Integrators vet this id. Any source edit (including a comment), an SDK bump, or
a build-options change re-hashes it. If the change is intended and this id has
never been uploaded to a participant, update
circle-api-stablecoin-token-split-v1/PACKAGE_ID in the same commit. Once it has
been uploaded anywhere, ship circle-api-stablecoin-token-split-v2 instead.
MSG
  exit 1
fi

echo "interface package id ok: ${actual}"
