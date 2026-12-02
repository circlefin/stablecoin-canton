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

# Verify that each production package still builds to the package id of any
# released DAR with the same name and version. A participant that has the
# released DAR rejects a different package under that version.
#
# Compares main package ids, not bytes. Note that a package id is a hash over
# the package contents, and Daml-LF embeds source line positions, so a change
# to a file header re-hashes the package. Such a change needs a version bump,
# which this check then reports as "not released yet" rather than a mismatch.
set -euo pipefail
shopt -s nullglob

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGES=(circle-api-stablecoin-token-split-v1 circle-stablecoin)

# inspect-dar lists each package as: <name>-<version>-<id> "<id>"
package_id() {
  (cd "$1" && dpm damlc inspect-dar "$2") \
    | awk -v p="$3-" -v dar="$2" '
        index($1, p) == 1 && length($1) == length(p) + 64 {
          gsub(/"/, "", $2); print $2; found = 1
        }
        END { if (!found) { print "error: no package " p "<id> in " dar > "/dev/stderr"; exit 1 } }'
}

status=0

for pkg in "${PACKAGES[@]}"; do
  pkg_dir="${ROOT_DIR}/${pkg}"
  version="$(awk '$1 == "version:" { print $2 }' "${pkg_dir}/daml.yaml")"
  dar_name="${pkg}-${version}.dar"
  released=("${ROOT_DIR}"/dars/releases/*/"${dar_name}")

  if (( ${#released[@]} == 0 )); then
    echo "${dar_name}: not released yet"
    continue
  fi

  built="${pkg_dir}/.daml/dist/${dar_name}"
  if [[ ! -f "${built}" ]]; then
    echo "error: ${built} not found; run 'make build' first" >&2
    exit 1
  fi

  actual="$(package_id "${pkg_dir}" "${built}" "${pkg}-${version}")"
  for dar in "${released[@]}"; do
    expected="$(package_id "${pkg_dir}" "${dar}" "${pkg}-${version}")"
    if [[ "${actual}" != "${expected}" ]]; then
      cat >&2 <<MSG
error: ${pkg} ${version} no longer builds to its released package id.
  released: ${expected} (${dar#"${ROOT_DIR}"/})
  built:    ${actual}

Bump the version in ${pkg}/daml.yaml. Participants that have the released
${version} reject a different package under the same version.
MSG
      status=1
    else
      echo "released package id ok: ${dar#"${ROOT_DIR}"/} ${actual}"
    fi
  done
done

exit "${status}"
