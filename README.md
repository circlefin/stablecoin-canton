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

# stablecoin-canton

Daml smart contracts implementing Circle's stablecoins on the
[Canton Network](https://www.canton.network/), following the
[CIP-0112](https://github.com/global-synchronizer-foundation/cips/blob/main/cip-0112/cip-0112.md)
token standard.

The templates are asset-neutral and take their asset identity from
`HoldingV2.InstrumentId`, so USDC and EURC are runtime instances of the same
package rather than separate deployments.

## Packages

| Package | Contents |
|---|---|
| `circle-api-stablecoin-token-split-v1` | the public `TokenSplitFactory` interface under `Circle.Api.Stablecoin.*`. Declarations only, no templates. |
| `circle-stablecoin` | the production templates and utilities, under `Circle.Stablecoin.*`. |
| `circle-stablecoin-tests` | integration and property tests. |
| `circle-stablecoin-tests-fixtures` | attacker-shaped templates used by adversarial tests, kept in their own package so they carry a distinct package identity. |

`TokenSplitFactory` fills a gap in the token standard rather than extending it.
`TransferFactory_Transfer` produces one receiver output plus optional change, so
an N-way (N >= 3) reshape of a single account's holdings is not expressible
through CIP-0112 alone.

The interface is a separate package because Daml interface definitions cannot
be upgraded: re-declaring one in a later version of the same package does not
type check, even when it is unchanged, and a package that depends on an
interface definition can never move that dependency to a new version. Keeping
the declarations in a package of their own lets the implementation evolve
while the interface's identity stays put.

## Released DARs

Upload the DARs in `dars/releases/<network>/` to your participant node. See
[dars/releases/README.md](dars/releases/README.md) to verify them.

## Package ids

A package id is a hash of the compiled package, so rebuilding this source
reproduces the exact id a participant node vets. `make verify-release-ids`
checks this against the released DARs.

Package ids are sensitive to more than behaviour. Daml-LF records source line
positions, so a change in the number of lines above a declaration re-hashes the
package even when nothing semantic changed; so does the version string. A
version bump therefore accompanies essentially any source change.

## Prerequisites

- **Java 21+** — required by the Daml toolchain.
- **[`dpm`](https://docs.canton.network/sdks-tools/overview)** — the Digital
  Asset Package Manager. `make setup` installs it, pinned by digest, and puts
  it in `~/.dpm`. Add `~/.dpm/bin` to your `PATH`.

  Use `make setup` rather than the installer in Digital Asset's documentation,
  which installs the full SDK component set. This repository installs only the
  Apache-2.0 compiler components it needs — `damlc`, plus `daml-script` for the
  test packages — each pinned by digest in the package's `daml.yaml`.
- **[pre-commit](https://pre-commit.com/)** — for the git hooks
  (`brew install pre-commit`, then `make hooks`).

## Build and test

```sh
make setup              # fetch pinned compiler components, verify vendored DARs
make build              # build every package in the workspace
make test               # Daml Script and property tests
make daml-lint          # compiler lint
make verify             # checksums + package ids + tests + lint
make lint               # pre-commit run --all-files
make clean
```

## Documentation

- [docs/modules.md](docs/modules.md) — package architecture and module tree.
- [docs/intent-payload.md](docs/intent-payload.md) — the signed-intent encoding.
- [docs/toolchain.md](docs/toolchain.md) — SDK and Daml-LF pins.
- [docs/vendoring.md](docs/vendoring.md) — how upstream artifacts are pinned.
- [dars/vendor/SOURCE.md](dars/vendor/SOURCE.md) — vendored DAR inventory.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Please report security issues through
the process in [SECURITY.md](SECURITY.md) rather than as a public issue.

## Licence

Apache-2.0. See [LICENSE](LICENSE).
