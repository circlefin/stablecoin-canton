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

# Signed intent payload

Wire format for the payload an authorized signer signs and
`CircleStablecoinState_ExerciseChoiceFromIntent` verifies.
`Circle.Stablecoin.IntentEncoding` implements both directions.

Packed big-endian bytes, hex encoded. Integers are fixed width, variable-length
values carry a 4-byte length prefix. No delimiters, so no escaping.

## Envelope

| Field             | Width | Encoding                                    |
| ----------------- | ----- | ------------------------------------------- |
| `magic`           | 4     | `915d7818`                                  |
| `version`         | 4     | currently `1`                               |
| `instrumentAdmin` | 4 + n | length, then UTF-8 of the party id          |
| `instrumentId`    | 4 + n | length, then UTF-8                          |
| `actor`           | 4 + n | length, then UTF-8 of the party id          |
| `nonce`           | 8     | unsigned                                    |
| `expiresAt`       | 8     | microseconds since the Unix epoch, unsigned |
| `argsTag`         | 2     | see below                                   |
| `argsBody`        | n     | constructor fields in declaration order     |

- `magic` is the first 4 bytes of `keccak256(utf8(intentDomain))`, where
  `intentDomain` is `circle.stablecoin.SignedIntent`. Derived in code, not
  hardcoded.
- `version` is checked before any other field is interpreted. A mismatch is
  rejected rather than reinterpreted.
- Integers are 8 bytes, but Daml `Int` is signed 64-bit, so the accepted range
  is 0 to 2^63-1. A `uint64` above that decodes to nothing and the payload is
  rejected, so do not emit one.
- `expiresAt` must satisfy `0 <= micros <= maxExpiryMicros`, that is
  9999-12-31T23:59:59.999999Z. Anything outside is rejected, because Daml's
  `Time` cannot represent it.

## Field encodings

| Daml type         | Encoding                                    |
|-------------------|---------------------------------------------|
| `Int`             | 8 bytes, big-endian, 0 to 2^63-1            |
| `Text`            | 4-byte length, then UTF-8                   |
| `Party`           | as `Text`, over the party id                |
| `Decimal`         | 4-byte length, then the decimal string      |
| `[PublicKeyHex]`  | 4-byte count, then each element as `Text`   |
| `[Party]`         | 4-byte count, then each element as `Party`  |
| `SignerKeyConfig` | `keys` as a list, then `threshold` as `Int` |
| `MonitorScope`    | 1 byte, the scope code listed under tag 19  |

### Decimals

Amounts are the exact decimal string, so any precision up to `Numeric 10` works
with no per-instrument constant.

Reproduce the string, do not format the number. Three rules make it canonical:

1. Reject anything finer than 10 decimal places rather than rounding it.
2. Trim trailing zeros, but keep at least one digit after the point.
3. Normalise negative zero to `0.0`.

Which gives:

| Value  | Encodes the UTF-8 of |
| ------ | -------------------- |
| `1.0`  | `1.0`                |
| `0.0`  | `0.0`                |
| `1.50` | `1.5`                |
| `-1.5` | `-1.5`               |

The decoder is deliberately more permissive than the encoder: `1`, `1.0`, `1.00`,
`01.0` and `+1.0` all decode to the same amount. That is safe because the
signature covers the exact bytes and the nonce prevents replay, so a second
spelling of an intent is a second signature over the same nonce and only one can
execute. Tightening it would mean re-encoding and comparing, which is the
byte-identity requirement this format exists to avoid. Emit the canonical form
anyway.

Sign and magnitude are encoded faithfully. Rejecting a negative amount is
dispatch's job: decoding runs before signature verification, so rejecting here
would abort rather than fail as a typed rejection.

There is no upper bound to look for. Allowances are deliberately uncapped, and
the only ceiling is `Numeric 10` itself, which a value has to fit for the decode
to succeed at all.

## Argument tags

Version 1 tags are contiguous. Changing any tag invalidates pre-signed intents,
so reassignment requires a coordinated encoder rollout and vector regeneration.

| Tag | Constructor                    |
|-----|--------------------------------|
| 0   | `IncrementMinterAllowanceArgs` |
| 1   | `ConfigureMinterArgs`          |
| 2   | `RemoveMinterArgs`             |
| 3   | `ConfigureControllerArgs`      |
| 4   | `RemoveControllerArgs`         |
| 5   | `PauseArgs`                    |
| 6   | `UnpauseArgs`                  |
| 7   | `BlocklistArgs`                |
| 8   | `UnblocklistArgs`              |
| 9   | `UpdateMasterMinterArgs`       |
| 10  | `UpdateBlocklisterArgs`        |
| 11  | `UpdateUnblocklisterArgs`      |
| 12  | `UpdatePauserArgs`             |
| 13  | `ProposeOwnerTransferArgs`     |
| 14  | `AcceptOwnershipArgs`          |
| 15  | `CancelOwnerTransferArgs`      |
| 16  | `SetAuthorizedSignerKeyArgs`   |
| 17  | `UpdateMetadataUpdaterArgs`    |
| 18  | `UpdateMetadataArgs`           |
| 19  | `UpdateMonitorsArgs`           |
| 20  | `UpdateAllowedRelayersArgs`    |

Tag 19 is owner-authorized and replaces one monitor list. Its body is a 1-byte
scope code followed by the `[Party]` encoding above (4-byte count, then each
length-prefixed Party):

| Code | Scope                   |
|------|-------------------------|
| 0    | `AdminScope` (rejected) |
| 1    | `MovementScope`         |
| 2    | `SupplyScope`           |
| 3    | `BlocklistScope`        |
| 4    | `PauseScope`            |
| 5    | `KeyRotationScope`      |
| 6    | `MintConfigScope`       |

Unknown scope codes are rejected at decode. `AdminScope` decodes but always
rolls the intent back, as no carrier holds an admin list. Duplicate parties
roll the intent back. Each scope replaces only the carrier that owns it: the
transfer event emitter for movement, the total-supply singleton for supply,
and the admin event emitter for the rest. Every tag-19 update emits
`AdminEvent_MonitorsUpdated` with the scope and the old and new lists. See
[`modules.md`](modules.md#observer-scopes) for which events each scope
observes.

Tag 20 is owner-authorized and replaces `CircleStablecoinState.allowedRelayers`
wholesale. Its body is the `[Party]` encoding above, with no other fields. The
decoder caps the declared count at `maxListElements` before reading any
element, as it does for every length-prefixed list. Duplicate parties roll the
intent back. An empty replacement rolls the intent back too: it would leave no
party able to submit any future intent, including the one that would restore
the set. Non-empty is not the same as usable, and nothing on ledger can check
the difference: a set holding only a mistyped, unhosted or offboarded party
locks out pause, signer-key rotation and this intent itself just as an empty
one would. Recovery from that is off the intent path entirely — the instrument
admin archives and recreates the state contract as its sole signatory. Every
tag-20 update emits `AdminEvent_AllowedRelayersSet` with the old and the new
set, each in canonical order rather than the submitted order. Neither monitors
nor the relayers observe it. The
old set is on the event because readers of the event stream cannot read the
state contract, so the revoked relayer is otherwise unrecoverable from it.

## Digest and signing

Sign `sha256` of the payload as a prehashed input. The choice hashes the payload
as received rather than re-encoding it, so an off-ledger encoder only has to
produce bytes that decode to the intended intent, not bytes identical to this
encoder's output.

`DA.Crypto.Text.secp256k1WithEcdsaOnly` does no hashing of its own, so a signer
configured to hash-then-sign produces signatures this rejects.

`sha256` rather than `keccak256`, which the xReserve payload uses: keccak256 is
absent from Go's standard library and is not SHA3-256, so reaching for
`sha3.New256()` yields a silently wrong digest. This format is not byte-compatible
with that payload anyway.

Signatures and public keys are DER, hex encoded. Persisted public keys must use
the 88-byte X.509 SubjectPublicKeyInfo encoding for secp256k1 required by
`DA.Crypto.Text`; malformed lengths, non-hex text, and other DER/curve prefixes
are rejected. Verification is plain ECDSA, so high-S signatures are accepted
and no low-S normalisation is needed.

## Choice

    CircleStablecoinState_ExerciseChoiceFromIntent
      relayer    : Party
      payload    : BytesHex
      signatures : [(Int, SignatureHex)]
      extraArgs  : ExtraArgs

`signatures` are `(keyIndex, signature)` pairs against the actor's registered
`keys`. Indices must be strictly ascending and signatures distinct, every
signature supplied must verify, and the count must reach the actor's threshold.

`relayer` must be in `CircleStablecoinState.allowedRelayers`. That is checked
first, before the payload is decoded: a confirming participant takes the lock
on the state contract when it decrypts the request and releases it on the
mediator verdict, so everything before the abort runs inside that window. What
prevents a full-deadline stall is the admin's participant rejecting, which lets
the mediator decide without the relayer's response. It gates who may submit,
not what may be done: the pre-authorized signatures remain the authorization.

The relayer is neither signatory nor observer on the state contract, so a
submission has to carry the contracts the choice touches as disclosures: the
state contract, the instrument's admin event emitter, and whatever else the
intent's applier resolves by key:

- `BlocklistArgs`, `UnblocklistArgs`: the blocklist.
- `IncrementMinterAllowanceArgs`, `ConfigureMinterArgs`, `RemoveMinterArgs`:
  the minter's `CircleStablecoinMinterState`. Required whenever the minter is
  in `CircleStablecoinState.enabledMinters`, because the applier resolves it
  with `fetchByKey` and aborts without it. `ConfigureMinterArgs` for a minter
  that is *not* in the set needs any existing contract disclosed too: that
  branch refuses to create over a contract it can see, so an undisclosed one
  goes undetected.
- `UpdateMonitorsArgs`: for `MovementScope`, the transfer event emitter; for
  `SupplyScope`, the total-supply singleton; for the admin-emitter scopes,
  nothing further.

Without them the submission cannot see what it is exercising against.

Callers can use `extraArgs.meta` for transaction correlation. This metadata is
not part of the signed payload and does not affect intent authorization or
dispatch.

The choice decodes the payload and dispatches on the decode, so what was signed
determines what executes. The signature is verified as soon as the envelope has
been decoded and before the arguments are, so neither the argument decode nor
any later check runs on unauthenticated input.

Because the instrument arrives inside the payload rather than being read off the
contract, the choice checks it against the contract's own instrument. Without
that, a payload signed for one instrument would be replayable against another.

## Limits

| Limit | Value |
| --- | --- |
| Payload size | 32768 bytes |
| Elements in any length-prefixed list | 64 |

Both are checked before any element is read. A declared count above the element
limit fails on the count, before the decoder reads past it. A count at or below
the limit is read element by element, so a payload that declares more entries
than it carries still fails by running past the end.

The element limit applies to `keys` in a signer-key configuration and to
`newMonitors`. The size limit is sized to admit 64 elements of either kind at
their largest: 64 public keys is 11805 bytes, and 64 maximum-length party IDs
is 17133 bytes. Raising the element limit without raising the size limit makes
the size limit bind first, so a list would stop short of the count stated here;
raising the size limit alone changes nothing. Reading is linear in the payload
per element, so the element limit also bounds how long a payload at the size
limit takes to decode.

## Decoding

`decodeIntentPayload` is total: malformed input returns `Left`, and trailing
bytes are rejected so a payload has exactly one interpretation.

Decoding is split: `decodeIntentHeader` reads the envelope through `expiresAt`
and returns a cursor at the argument tag, and `decodeIntentArgs` reads the rest.
The choice verifies the signatures between the two, so an unauthenticated
payload never reaches the variable-length arguments.

Payloads must be lowercase hex with no `0x` prefix. Non-hex input is rejected
before the first field and the magic comparison is case-sensitive, but later
fields are not checked for case: hashing lowercases first, so uppercase there
decodes to the same intent under the same signature.

Vectors, round trips and boundary cases live in
`Circle.Stablecoin.Test.Intent.Framework`.

## Status

- `nonce` is the exact successor. Decided rather than open: external key custody relies
  on a consumed slot implicitly invalidating every other intent pre-signed at
  that slot, which is how emergency rotation works on EVM today, and pairs
  ordering with `expiresAt` for two independent dimensions of control. A derived
  nonce with a used-set would be order-independent and would remove that lever.
- Every successfully applied intent consumes the actor's nonce, including a
  semantically unchanged `SetAuthorizedSignerKeyArgs`. Failed and unsupported
  intents leave the nonce unchanged.
- Signer-key configuration equality compares threshold and ordered keys while
  treating hex casing as insignificant. A casing-only submission keeps the
  stored casing and emits no signer-key event; key reordering is a change because
  signatures identify keys by list index.
- Machine-readable vectors are in `docs/intent-vectors.json`, generated by
  `scripts/gen-intent-vectors.py`, an implementation
  written from this document rather than from the encoder, so a wrong but
  self-consistent encoding cannot pass them.
- Deployment requirements. Monitor carriers are fresh-only: they are not
  upgrade-compatible with earlier package versions, so an existing carrier
  cannot be upgraded in place. Each carrier must be created with its scope
  party already listed, since full-history onboarding depends on it. Before
  deploying, establish scope-party and admin-observer identity, ownership,
  hosting and authorization, and evidence of per-scope delivery and
  isolation across the parties involved.
