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

# Vendored DARs

CIP-0112 API and utility DARs come from
[`canton-network/splice`](https://github.com/canton-network/splice) at
`SPLICE_COMMIT`, which is the tagged release `0.7.5`, and retain their
Apache-2.0 license.

The test-only `daml-props` DAR comes from
[`OpenZeppelin/daml-props`](https://github.com/OpenZeppelin/daml-props) at
`DAML_PROPS_COMMIT`. It is MIT-licensed and experimental.

Their licence texts are reproduced in [`LICENSES/`](LICENSES/README.md), as
those licences require.

`SHA256SUMS` is the authoritative artifact inventory. See
[`docs/vendoring.md`](../../docs/vendoring.md) for update instructions.
