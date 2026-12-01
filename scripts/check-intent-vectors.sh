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

# Guards the one property that makes the intent vectors worth having: that they
# come from an implementation of docs/intent-payload.md rather than from the Daml
# encoder. Without this, someone can regenerate the literals from encoder output
# and the tests keep passing while checking nothing.
#
# Fails if the committed JSON vector file, or the vector table embedded in the
# Daml test, have drifted from what the generator produces.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GENERATOR="${ROOT_DIR}/scripts/gen-intent-vectors.py"
JSON="${ROOT_DIR}/docs/intent-vectors.json"
TEST="${ROOT_DIR}/stablecoin-tests/daml/Circle/Stablecoin/Test/Intent/Framework.daml"

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

python3 "${GENERATOR}" --json > "${work}/expected.json"
if ! diff -q "${work}/expected.json" "${JSON}" > /dev/null; then
  echo "error: ${JSON} is stale." >&2
  echo "  regenerate: python3 scripts/gen-intent-vectors.py --json > docs/intent-vectors.json" >&2
  exit 1
fi

# Compared as an exact block rather than by searching for each payload: a
# presence check passes when a row is deleted but its payload happens to appear
# elsewhere in the file, and never looks at the `IntentArgs` expression the
# payload is asserted against. This pins the table to the generator's output on
# both, at the cost of coupling to the binding name and its indentation.
TABLE_BINDING="independentVectors"
awk -v binding="${TABLE_BINDING}" \
  '$0 == binding " =" {found = 1; next} found && $0 == "  ]" {print; exit} found' \
  "${TEST}" > "${work}/actual-table"

if [ ! -s "${work}/actual-table" ]; then
  echo "error: could not find the ${TABLE_BINDING} table in $(basename "${TEST}")." >&2
  echo "  this check expects '${TABLE_BINDING} =' on its own line, ending with '  ]'." >&2
  exit 1
fi

python3 "${GENERATOR}" > "${work}/expected-table"
if ! diff -q "${work}/expected-table" "${work}/actual-table" > /dev/null; then
  echo "error: the ${TABLE_BINDING} table in $(basename "${TEST}") has drifted." >&2

  # Names the vectors that differ. Falls back to a raw diff when the table is not
  # in the shape it can parse, which is the case a per-vector report cannot
  # describe anyway.
  set +e
  python3 "${ROOT_DIR}/scripts/diff-intent-vectors.py" \
    "${work}/expected-table" "${work}/actual-table" >&2
  attributed=$?
  set -e
  if [ "${attributed}" -ne 1 ]; then
    diff -u --label expected --label "in ${TABLE_BINDING}" \
      "${work}/expected-table" "${work}/actual-table" >&2 || true
  fi

  echo "  regenerate the table: python3 scripts/gen-intent-vectors.py" >&2
  exit 1
fi

count="$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["vectors"]))' "${JSON}")"
echo "intent vectors: JSON current and all ${count} match the Daml table exactly"
