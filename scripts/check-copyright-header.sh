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

# Autofix missing Apache-2.0 headers, then exit 1 so the commit is retried.
# Hard-fails on any surviving proprietary header: this repository is published
# to circlefin/stablecoin-canton, so such a header is a publication defect,
# not something to autofix.
#
# Usage:
#   ./scripts/check-copyright-header.sh [files...]
# With no args: staged added/modified/renamed paths (git diff --cached).
set -euo pipefail

comment_style() {
  file=$1
  base=$(basename "$file")
  ext="${file##*.}"
  case "$base" in
    Makefile|makefile|GNUmakefile|.gitignore|.gitattributes) echo "#"; return ;;
  esac
  case "$ext" in
    sh|yml|yaml|toml|ignore) echo "#" ;;
    daml) echo "--" ;;
    go|cpp|c|h|java|rs|ts|tsx|js|jsx|mjs|mts) echo "//" ;;
    md) echo "html" ;;
    *) echo "#" ;;
  esac
}

# Hook for paths exempt from the Apache-2.0 header requirement below. Every
# file in this repository carries the header, so nothing is exempt.
is_private_path() {
  return 1
}

should_skip() {
  file=$1
  base=$(basename "$file")
  ext="${file##*.}"

  # Build / generated Daml output (normally gitignored).
  case "$file" in
    .daml/*|*/.daml/*) return 0 ;;
    # Verbatim third-party licence texts. Reproduced as the upstream
    # licences require, so they must not be rewritten.
    dars/vendor/LICENSES/*.txt) return 0 ;;
  esac

  is_private_path "$file" && return 0

  case "$base" in
    LICENSE|SHA256SUMS|SPLICE_COMMIT|DAML_PROPS_COMMIT|CODEOWNERS|go.mod|go.sum|package-lock.json|yarn.lock|pnpm-lock.yaml|renovate.json|sonar-project.properties) return 0 ;;
  esac
  case "$ext" in
    dar|json|jsonc|png|jpg|jpeg|gif|webp|pdf|wasm|jar|zip|gz|tgz|xz|bin|lock) return 0 ;;
  esac
  [[ -f "$file" ]] || return 0
  return 1
}

# Circle's standard notice, verbatim from the circle-oss-setup
# /oss-copyright skill.
#
# Note for whoever edits this block: Daml-LF embeds source line positions,
# so the number of lines before a module's first declaration is part of the
# package hash. The hash covers source positions, not comment text, so a
# reworded comment is free but an added or removed line is not. Changing the
# line count here re-hashes every production package, so any package already
# released needs a version bump, and the interface package additionally needs
# its PACKAGE_ID refreshed, or make verify-package-id (which runs
# scripts/verify-interface-package-id.sh) and scripts/verify-released-package-ids.sh
# will fail.
license() {
  year=$(date +'%Y')
  style=$(comment_style "$1")

  if [[ "$style" == "html" ]]; then
    cat <<EOF
<!--
Copyright (c) ${year}, Circle Internet Group, Inc. All rights reserved.

SPDX-License-Identifier: Apache-2.0

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
-->

EOF
    return
  fi

  comment=$style
  cat <<EOF
${comment} Copyright (c) ${year}, Circle Internet Group, Inc. All rights reserved.
${comment}
${comment} SPDX-License-Identifier: Apache-2.0
${comment}
${comment} Licensed under the Apache License, Version 2.0 (the "License");
${comment} you may not use this file except in compliance with the License.
${comment} You may obtain a copy of the License at
${comment}
${comment}     http://www.apache.org/licenses/LICENSE-2.0
${comment}
${comment} Unless required by applicable law or agreed to in writing, software
${comment} distributed under the License is distributed on an "AS IS" BASIS,
${comment} WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
${comment} See the License for the specific language governing permissions and
${comment} limitations under the License.

EOF
}

files=("$@")
if [[ "${#files[@]}" -eq 0 ]]; then
  while IFS= read -r line; do
    [[ -n "$line" ]] && files+=("$line")
  done < <(git diff --name-only --diff-filter=AMR --cached)
fi

# A proprietary header must never reach the public mirror. Refuse to autofix:
# the file needs the old block removed, not a second header stacked on top.
files_with_confidential=()
for file in "${files[@]}"; do
  should_skip "$file" && continue
  if grep -q "Circle Internet Group, Inc\. CONFIDENTIAL" "$file"; then
    files_with_confidential+=("$file")
  fi
done

if [[ "${#files_with_confidential[@]}" -ne 0 ]]; then
  echo "error: Circle CONFIDENTIAL header found in a repository published to" >&2
  echo "       circlefin/stablecoin-canton. Remove the proprietary block and" >&2
  echo "       replace it with the Apache-2.0 header:" >&2
  printf '         %s\n' "${files_with_confidential[@]}" >&2
  exit 1
fi

files_without_license=()
for file in "${files[@]}"; do
  should_skip "$file" && continue
  if ! grep -q -F "SPDX-License-Identifier: Apache-2.0" "$file"; then
    files_without_license+=("$file")
  fi
done

if [[ "${#files_without_license[@]}" -eq 0 ]]; then
  exit 0
fi

for file in "${files_without_license[@]}"; do
  dir=$(dirname "$file")
  # Portable mktemp (avoid GNU-only mktemp -p).
  temp=$(mktemp "${dir}/.copyright.XXXXXX")

  # Shebang must stay on line 1 for scripts; insert the header after it.
  if head -n 1 "$file" | grep -q '^#!'; then
    {
      head -n 1 "$file"
      license "$file"
      tail -n +2 "$file"
    } >"$temp"
  else
    license "$file" | cat - "$file" >"$temp"
  fi

  mv "$temp" "$file"
  echo "added copyright header: $file" >&2
done

exit 1
