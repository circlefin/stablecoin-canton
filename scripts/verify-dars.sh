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

# Verify integrity of vendored DARs under dars/vendor/ and released DARs under
# dars/releases/.
set -euo pipefail
shopt -s nullglob

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "${ROOT_DIR}/dars/vendor"
shasum -a 256 -c SHA256SUMS

# A checkout with no releases yet has nothing further to check.
if [[ ! -d "${ROOT_DIR}/dars/releases" ]]; then
  echo "dars/releases: not present; skipping released-DAR checks"
  exit 0
fi

cd "${ROOT_DIR}/dars/releases"
shasum -a 256 -c SHA256SUMS

status=0

# Any participant node may upload every file in an environment folder, so each
# one must be a DAR listed in SHA256SUMS.
while IFS= read -r -d '' file; do
  path="${file#./}"
  # Ignored local files such as .DS_Store never reach GitHub.
  if git check-ignore -q -- "${path}" 2>/dev/null; then
    continue
  fi
  if [[ -L "${file}" ]]; then
    echo "dars/releases/${path}: symlink; commit the DAR itself" >&2
    status=1
  elif [[ "${path}" == */*/* ]]; then
    echo "dars/releases/${path}: nested folder; keep DARs at the top level" >&2
    status=1
  elif [[ "${path}" != *.dar ]]; then
    echo "dars/releases/${path}: not a DAR" >&2
    status=1
  elif ! awk -v p="${path}" '$2 == p { found = 1 } END { exit !found }' SHA256SUMS; then
    echo "dars/releases/${path}: not listed in SHA256SUMS" >&2
    status=1
  fi
done < <(find . -mindepth 2 ! -type d -print0)

# Promotion copies the Testnet DAR. A rebuild can change the package ID.
for dar in mainnet/*.dar; do
  if ! cmp -s "${dar}" "testnet/${dar#mainnet/}"; then
    echo "dars/releases/${dar}: missing from or differs from testnet/" >&2
    status=1
  fi
done

exit "${status}"
