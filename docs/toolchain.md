<!--
Copyright (c) 2026, Circle Internet Group, Inc. All rights reserved.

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

# Toolchain

Each package pins its compiler components, by digest, and its Daml-LF target
in its `daml.yaml`. The components are pinned individually rather than through
`dpm install <sdk-version>`, which resolves the whole SDK manifest.
Packages that define templates use stable LF 2.3 because contract
keys require it. `circle-api-stablecoin-token-split-v1` declares no templates
and targets LF 2.1, matching the CIP-0112 API DARs so integrators on 2.1 can
compile against it. Vendored CIP-0112 packages retain their upstream LF version
and are consumed as `data-dependencies`.

The multi-package build compiles `circle-api-stablecoin-token-split-v1` (the
public interface), `circle-stablecoin` (all production templates + utilities),
`circle-stablecoin-tests` and `circle-stablecoin-tests-fixtures` in dependency
order. `circle-stablecoin` and the test packages list the vendored CIP-0112
DARs and the interface DAR under `data-dependencies`; the test packages
additionally list the built `circle-stablecoin` DAR.

Use `make setup` to fetch the pinned components, `make verify` for the complete
compiler/test/lint suite, and `make lint` for repository checks. Reproducing a
vendored artifact may require the SDK selected by that artifact's upstream
manifest; see [vendoring](vendoring.md).
