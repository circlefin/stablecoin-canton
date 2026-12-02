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

.PHONY: build test clean verify-dars verify-vectors verify-package-id verify-release-ids setup hooks lint daml-lint verify

# Pinned so the default goal does not depend on the order targets are read in.
.DEFAULT_GOAL := build

build:
	dpm build --all

test: build
	cd stablecoin-tests && dpm test

clean:
	dpm clean --all
	rm -rf .daml \
	  circle-api-stablecoin-token-split-v1/.daml \
	  circle-stablecoin/.daml \
	  stablecoin-tests/.daml \
	  stablecoin-tests-fixtures/.daml

verify-dars:
	./scripts/verify-dars.sh

verify-vectors:
	./scripts/check-intent-vectors.sh

verify-package-id: build
	./scripts/verify-interface-package-id.sh

verify-release-ids: build
	./scripts/verify-released-package-ids.sh

daml-lint:
	cd circle-api-stablecoin-token-split-v1 && find daml/Circle/Api -name '*.daml' -print0 | xargs -0 dpm damlc lint
	cd circle-stablecoin && find daml/Circle/Stablecoin -name '*.daml' -print0 | xargs -0 dpm damlc lint
	cd stablecoin-tests && find daml/Circle/Stablecoin/Test -name '*.daml' -print0 | xargs -0 dpm damlc lint
	cd stablecoin-tests-fixtures && find daml/Circle/Stablecoin/Test -name '*.daml' -print0 | xargs -0 dpm damlc lint

verify: verify-dars verify-vectors verify-package-id verify-release-ids test daml-lint

setup:
	./scripts/setup.sh

hooks:
	@command -v pre-commit >/dev/null || (echo "Install pre-commit: brew install pre-commit" >&2 && exit 1)
	pre-commit install

lint:
	@command -v pre-commit >/dev/null || (echo "Install pre-commit: brew install pre-commit" >&2 && exit 1)
	pre-commit run --all-files
