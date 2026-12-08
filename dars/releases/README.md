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

# Released DARs

The DARs Circle has released, one folder per Canton network. Upload the DARs in
the folder for your network to your participant node.

```text
dars/releases/
├── SHA256SUMS
├── testnet/
└── mainnet/
```

## Verify

Check the files against their checksums:

```sh
cd dars/releases
shasum -a 256 -c SHA256SUMS
```

Check that the source in this repository builds to the package ids of the
released DARs of the same version. See the top-level README for setup.

```sh
make verify-release-ids
```
