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

# Package architecture

The repository ships four DARs:

- `circle-api-stablecoin-token-split-v1` — the public `TokenSplitFactory`
  interface, under `Circle.Api.Stablecoin.*`. Declarations only, no
  templates. Targets LF 2.1 like the CIP-0112 API DARs so integrators on
  2.1 can compile against it, and its package id is pinned in
  `circle-api-stablecoin-token-split-v1/PACKAGE_ID` and checked by
  `make verify-package-id`.
- `circle-stablecoin` — all production templates and utilities, under the
  `Circle.Stablecoin.*` module namespace. One DAR that wallet operators
  vet and track a version window on. Depends on both CIP-0056 v1 and
  CIP-0112 v2 API DARs (holding, transfer instruction, allocation, and
  allocation instruction (factory) interfaces for both generations).
- `circle-stablecoin-tests` — integration and property tests. Depends on
  `circle-stablecoin` and daml-script. Not shipped.

- `circle-stablecoin-tests-fixtures` — attacker-shaped templates used by the
  adversarial tests. Kept separate so its templates get a distinct package
  id, which is what lets those tests model an attacker-controlled DAR. Not
  shipped.

`circle-stablecoin` and `circle-stablecoin-tests` both take the interface
DAR as a `data-dependency`.

Module tree under `circle-stablecoin/daml/Circle/Stablecoin/`. Layout
follows the utility-registry convention: a primary template lives at
`X.daml` alongside a sibling directory `X/` that groups its satellite
modules, while pure groupings (no dominant template) are directory-only.

```
Circle/Stablecoin/
├── Common/                     (pure utilities, no templates)
│   ├── Types.daml              — IntentArgs ADT, SignerKeyConfig, hex aliases
│   ├── SignatureVerifier.daml  — signature verification (pure)
│   └── IntentEncoding.daml     — packed-binary intent codec (pure)
├── Holding.daml                — `CircleStablecoinHolding` template
├── Holding/
│   └── Preapproval.daml        — `CircleStablecoinHoldingPreapproval`
├── State.daml                  — state hub, intent dispatch, apply helpers
├── Instrument/                 (per-instrument singletons + role setup)
│   ├── Blocklist.daml
│   ├── MinterState.daml
│   ├── TotalSupply.daml
│   ├── AdminEventEmitter.daml
│   └── TransferEventEmitter.daml
├── Transfer/                   (transfer flow, grouping)
│   ├── Factory.daml
│   ├── Instruction.daml
│   ├── MintFactory.daml
│   └── Settlement.daml         — direct-settlement helpers (input checks, debit and credit)
├── Allocation.daml             — core `CircleStablecoinAllocation` template + settle/cancel/withdraw core helpers
└── Allocation/
    ├── Dispatch.daml           — input validators + `promote` / `promoteCore`
    └── Factory.daml            — v2/v1 allocation factory + v1 companion + settlement factory (`promoteV1`)
```

## Upgrade approach

Non-SCU changes to any template are handled by defining a `TemplateV2`
alongside `Template` in the same package. This is the Splice/CIP-0112
§5.1 pattern: `AmuletAllocation` and `AmuletAllocationV2` coexist
because CIP-0112 §5.1 requires one allocation template that works for
v1 flows and one for v2-only flows. The two templates do not carry a
cross-conversion choice — allocations are short-lived, so the flow that
authored them decides which template to use, and consumers project
through whichever interface they support. The single package version
bumps whenever any template gains a v2, and wallet operators track a
version window on that one DAR.

Package splits are only justified when the split maps to a role that
consumers wouldn't otherwise vet — e.g. a hypothetical
`circle-stablecoin-governance` for operator-only code. The litmus test:
if wallet providers would need to vet the extra package, it belongs in
`circle-stablecoin`.

An interface package is the exception, and the reason is the package id
rather than the vetting. Integrators have to vet it either way — it ships
inside `circle-stablecoin`'s DAR. But an interface's package id is part of
its identity, so any change to the module produces a new interface id and
breaks every integrator compiled against the old one. Keeping the
declarations in a package that holds nothing else lets the implementation
evolve on its own cadence while the id stays put. That is the whole
justification: without it, every `circle-stablecoin` release would rename
the interface.

## Asset identity

Production templates derive asset identity from `HoldingV2.InstrumentId`.
USDC and EURC are runtime instances that share the same package identity.
If an asset later needs incompatible behavior, it can fork a separate
package lineage without changing the shared model for other instruments.

## Keyed singleton uniqueness

An operational invariant enforced by admin-controlled bootstrap and
off-ledger deployment. On LF 2.3, `fetchByKey` resolves a matching active
contract but does not enforce single-match. Normal replacement flows test
the intended invariant with `queryAllByKey`, but target-participant
integration validation is still required because IDELedger key semantics
differ from Canton PV35.

## Observer scopes

Each event category has a monitor list that names one dedicated scope party.
Which vendor nodes host each scope party is decided off-ledger, so granting or
revoking a vendor never changes these lists. Scope parties are choice observers
on their own events only and are never stakeholders of a carrier.

A choice observer is an informee, and a transaction runs only if every
informee's participant has vetted the package, so a monitor can block every
event it observes. No list observes every event, so a monitor blocks only its
own category, and no monitor observes `AdminEvent_MonitorsUpdated` or any
carrier replacement, so any monitor can be rotated out. A reader that needs
every event reads as the instrument admin, the signatory of every carrier.

| Scope        | Carrier                                | Events observed                                                                               |
|--------------|----------------------------------------|-----------------------------------------------------------------------------------------------|
| Movement     | `CircleStablecoinTransferEventEmitter` | `EventLog_HoldingsChange` for every mint, burn, transfer, split, lock, unlock, and allocation |
| Supply       | `CircleStablecoinTotalSupply`          | `TotalSupply_Increment`, `TotalSupply_Decrement`                                              |
| Blocklist    | `CircleStablecoinAdminEventEmitter`    | `AdminEvent_Blocklisted`, `AdminEvent_Unblocklisted`                                          |
| Pause        | `CircleStablecoinAdminEventEmitter`    | `AdminEvent_Paused`, `AdminEvent_Unpaused`                                                    |
| Key rotation | `CircleStablecoinAdminEventEmitter`    | `AdminEvent_SignerKeySet`, `AdminEvent_RoleRotated`, `AdminEvent_OwnerTransfer*`              |
| Mint config  | `CircleStablecoinAdminEventEmitter`    | `AdminEvent_Controller*`, `AdminEvent_Minter*`                                                |
| None         | `CircleStablecoinAdminEventEmitter`    | `AdminEvent_MetadataUpdated`, `AdminEvent_MonitorsUpdated`, `AdminEvent_AllowedRelayersSet`   |

Account parties on a holdings change are observers alongside the monitors.
Admin events observe only monitors: the parties they name (minters,
controllers, blocklist targets, rotated roles, permitted relayers) are choice
arguments, not observers. `CircleStablecoinTransferEventEmitter` rejects any
holdings change whose observers omit a movement monitor, so every emitted
holdings change reaches the list. A code path that changes holdings without
logging an event is not caught by this check; use
`Circle.Stablecoin.MovementEvents` rather than the upstream
`Splice.TokenStandard.Utils` log helpers.

Monitors receive only the event nodes they observe, not the enclosing
transaction. Movement observers see the full `EventLog_HoldingsChange`
argument, including `transferLegSides.meta` and `extraArgs`, which can carry
caller-supplied text, but not holding contract payloads (only their IDs), the
command that triggered the change, or pending instructions and allocations.
Exposing more requires a contract change.

Mint-time allowance drawdown (`MinterState_DecrementAllowance`) emits no event.
The minted amount appears in the Movement and Supply scopes, and the mint leg's
counterparty is the CIP-0112 mint account, which names no party. The event's
`extraArgs.meta` carries the co-authorizing party under `circle.com/minter`, so
every movement monitor can attribute a mint, but no monitor sees the
allowance balance or its drawdown.

A direct transfer to a preapproved receiver settles inside
`Preapproval_Transfer`. The receiver signs the preapproval, so it is an
informee of the whole settlement and sees the sender's input holding IDs and
change amount, as with Canton Coin's `TransferPreapproval_SendV2`.

A mint to a preapproved receiver exercises `Preapproval_Mint`, which creates
the holding and logs the mint event. The receiver witnesses that exercise, so
it learns which minter minted, as do the monitors that observe the event. The allowance drawdown and supply increment run
beside it in the transfer factory, so the receiver sees neither the minter's
allowance nor the total supply. The admin and a minter can also exercise
`Preapproval_Mint` directly; that still logs the mint event but skips the
allowance and supply, as those two could anyway by creating a minter-owned
holding. Off-ledger reconciliation of active holdings against total supply
catches both.

### Monitor party visibility

Monitor party IDs are not confidential. Scope isolation limits which events a
party receives, not which monitor parties it can learn about:

- Every `EventLog_HoldingsChange` carries its observers as a choice argument,
  as the CIP-0112 interface requires, so any holder on a holdings change, and
  every movement monitor, sees the movement monitor IDs.
- Supply monitors observe the consuming `TotalSupply_Increment` and
  `TotalSupply_Decrement`, so their transaction trees also contain the
  successor `CircleStablecoinTotalSupply`, including the supply monitor list.
- Canton views typically carry the payloads of exercised contracts to every
  informee's participant. If so, every informee of an event, not only
  monitors, has the carrier delivered to its node. The admin event emitter
  holds every admin-scope list, so this reaches admin scope parties. The
  transfer event emitter holds the movement list, so this reaches account
  parties on a holdings change as well. This is not exposed through the Ledger
  API and must be confirmed against the target Canton version.

Only party IDs are exposed this way; no event data beyond a scope's own
category reaches its party. Hiding monitor IDs would need per-scope carriers,
a non-consuming supply event instead of choice observers on the consuming
supply choices, and still could not cover Movement.
