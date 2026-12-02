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

# Install dpm, fetch the pinned compiler components, and verify vendored DARs.
# Requires: Java 21+.
#
# This repository builds with damlc, plus daml-script for the test package.
# Each package pins those by digest in its daml.yaml.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Installs the pinned dpm if it is missing or at a different digest.
"${ROOT_DIR}/scripts/install-dpm.sh"
export PATH="${DPM_HOME:-${HOME}/.dpm}/bin:${PATH}"

# Installs the components each package pins. Must run before `dpm build`.
(cd "${ROOT_DIR}" && dpm install)
"${ROOT_DIR}/scripts/verify-dars.sh"
