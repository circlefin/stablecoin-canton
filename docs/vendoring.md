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

# Vendoring external DARs

External DARs are committed under `dars/vendor/` so package IDs remain
reproducible. `SHA256SUMS` verifies their contents, while the commit files
identify the independent upstream revisions. The instrument-generic production
packages all consume the same pinned CIP-0112 interfaces. They are build inputs
only and are not part of any release.

Only vendor artifacts imported by a package. When updating one, review the
upstream license and compatibility, refresh its pin and checksum, then run
`make verify`.

## Splice packages

Copy the prebuilt DARs from the pinned
[canton-network/splice](https://github.com/canton-network/splice) checkout. Do
not rebuild API packages unless changing their package identity intentionally.

```sh
git clone https://github.com/canton-network/splice.git
cd splice
git checkout "$(cat /path/to/stablecoin-canton/dars/vendor/SPLICE_COMMIT)"
cp daml/dars/<required-package>.dar /path/to/stablecoin-canton/dars/vendor/
```

If selecting a newer revision, update `SPLICE_COMMIT`, importing package
configuration, and checksums together. Pin the commit of a tagged release
rather than an arbitrary branch commit.

## daml-props

[`OpenZeppelin/daml-props`](https://github.com/OpenZeppelin/daml-props) is a
test-only property-testing library. Its maintainers mark it as experimental.
Build the pinned source unchanged with the SDK selected by its upstream
manifest:

```sh
git clone https://github.com/OpenZeppelin/daml-props.git /tmp/daml-props
cd /tmp/daml-props
git checkout \
  "$(cat /path/to/stablecoin-canton/dars/vendor/DAML_PROPS_COMMIT)"
dpm install
dpm build
dpm test
cp .daml/dist/daml-props-0.1.0.dar \
  /path/to/stablecoin-canton/dars/vendor/
```

If selecting a newer revision, update `DAML_PROPS_COMMIT` rather than
`SPLICE_COMMIT`.

## Refresh checksums

```sh
cd /path/to/stablecoin-canton/dars/vendor
shasum -a 256 *.dar | sort -k2 > SHA256SUMS
cd ../..
make verify
```
