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

# Contributing to stablecoin-canton

Thank you for your interest in contributing to this project!

## About this repository

This repository is published from Circle's internal development repository.
Source changes are authored and reviewed internally and then mirrored here, so
pull requests opened against this repository are not merged directly. We still
read every one — a pull request is a perfectly good way to show us exactly what
you have in mind, and we will carry the change through our internal review if
we take it.

Opening an issue first is usually the faster path for anything larger than a
small fix.

## How to Contribute

All contributions to this project are made subject to the terms of the
[Apache License 2.0](LICENSE). By submitting a contribution, you agree that
your contribution is licensed under those terms.

```sh
make setup    # install dpm and the pinned compiler components, verify vendored DARs
make verify   # compiler, tests, lint, package-ID and release-ID checks
```

Please run `make verify` before opening a pull request, and include the
reasoning behind any change to contract behaviour. Versioning and package
identity are handled on our side when a change is taken.

## Reporting Issues

Please open a GitHub issue for bug reports, feature requests, or questions.

## Security Vulnerabilities

Please do **not** file public GitHub issues for security vulnerabilities.
Report them privately through Circle's
[Bug Bounty Program](https://hackerone.com/circle-bbp).

## Code of Conduct

Please be respectful and constructive in all interactions.
