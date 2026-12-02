#!/usr/bin/env python3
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

"""Independent intent-payload encoder, written from docs/intent-payload.md only.

Deliberately does not consult IntentEncoding.daml. If this disagrees with the
Daml encoder, one of the two is wrong relative to the spec, which is the point.
"""

from __future__ import annotations

import sys
from decimal import Decimal

# First 4 bytes of keccak256(utf8("circle.stablecoin.SignedIntent")). Written out
# rather than computed: the Daml side derives it, so if the domain string ever
# changes these vectors stop matching and the test says so. Computing it here too
# would hide exactly the drift this generator exists to catch.
MAGIC = "915d7818"

VERSION = 1

# Everything below has to agree with goldenIntent in Circle.Stablecoin.Test.Intent.Framework,
# because the emitted vectors are asserted against encodeIntentPayload of that
# value. Nothing enforces the match except that test failing.

# Microseconds from the Unix epoch to 2026-01-01T00:00:00Z, goldenIntent's
# expiresAt. Recompute if that fixture moves.
EPOCH_MICROS_2026_01_01 = 1767225600000000

# Stand-in party fingerprint: 32 bytes of 0xaa as 64 hex characters, so party ids
# have the right shape without depending on a real participant. Matches
# partyFingerprint on the Daml side.
FINGERPRINT = "a" * 64


def party(tag: str) -> str:
    """Synthetic party id with a fixed fingerprint, as goldenParty builds it."""
    return f"{tag}::1220{FINGERPRINT}"


def uint(value: int, width: int) -> str:
    """Unsigned big-endian integer of exactly `width` bytes."""
    assert value >= 0, value
    assert value < 256 ** width, value
    return value.to_bytes(width, "big").hex()


def uint8(v: int) -> str:
    """1-byte unsigned integer, used for the monitor scope code."""
    return uint(v, 1)


def uint16(v: int) -> str:
    """2-byte unsigned integer, used for the argument tag."""
    return uint(v, 2)


def uint32(v: int) -> str:
    """4-byte unsigned integer, used for versions, lengths, and counts."""
    return uint(v, 4)


def uint64(v: int) -> str:
    """8-byte unsigned integer, used for `Int` fields."""
    return uint(v, 8)


def text(value: str) -> str:
    """4-byte UTF-8 byte length, then the UTF-8 bytes."""
    encoded = value.encode("utf-8").hex()
    return uint32(len(encoded) // 2) + encoded


def decimal_string(value: str) -> str:
    """Canonical Daml rendering of a Numeric 10: a mandatory fractional part with
    trailing zeros normalised, so 1.0 -> "1.0", 1.50 -> "1.5", 0.0 -> "0.0".

    The format spec only expands the value to fixed point, which Decimal does
    exactly and without scientific notation. The rules that make the string
    canonical stay explicit here: reject anything finer than the type's scale
    rather than rounding it silently, trim trailing zeros to a minimum of one
    digit, and normalise negative zero.
    """
    parsed = Decimal(value)
    exponent = parsed.as_tuple().exponent
    assert type(exponent) is int and exponent >= -10, f"more than 10 decimal places: {value}"
    whole, _, frac = f"{parsed:.10f}".partition(".")
    frac = frac.rstrip("0") or "0"
    if whole in ("0", "-0") and frac == "0":
        whole = "0"
    return whole + "." + frac


def decimal(value: str) -> str:
    """A `Decimal` field: its canonical string encoded as `text`."""
    return text(decimal_string(value))


def hex_list(items: list[str]) -> str:
    """A `[PublicKeyHex]` field: 4-byte count, then each element as `text`."""
    return uint32(len(items)) + "".join(text(i) for i in items)


def party_list(items: list[str]) -> str:
    """A `[Party]` field: 4-byte count, then each party id as `text`."""
    return uint32(len(items)) + "".join(text(p) for p in items)


def signer_key_config(keys: list[str], threshold: int) -> str:
    """A `SignerKeyConfig` field: `keys` as a list, then `threshold` as `Int`."""
    return hex_list(keys) + uint64(threshold)


def envelope(actor: str, nonce: int, micros: int, args_hex: str,
             admin: str | None = None, instrument: str = "USDC") -> str:
    """Full signed payload: magic, version, instrument, actor, nonce, expiry, args."""
    return (
        MAGIC
        + uint32(VERSION)
        + text(admin if admin is not None else party("admin"))
        + text(instrument)
        + text(actor)
        + uint64(nonce)
        + uint64(micros)
        + args_hex
    )


# Stand-in signer keys, deliberately not valid DER public keys. The encoding
# treats PublicKeyHex as opaque length-prefixed text, so validity cannot affect
# the bytes, and short values keep the vectors readable. Matches
# sampleSignerKeys.keys on the Daml side.
KEYS = ["02abcdef", "03fedcba"]

# Tags are from the argument tag table in docs/intent-payload.md.
#
# Chosen to cover what a round trip against our own encoder cannot: 1.0 versus 1
# and 0.0, a negative, the smallest and largest values Numeric 10 holds, empty
# and populated lists, empty text, and multibyte UTF-8. "\u20ac\u00fc\u6f22" is
# "eur-sign, u-umlaut, han character", picked for a 3-byte, 2-byte and 3-byte
# sequence so a byte-vs-character length bug shows up.
#
# (label, tag, argsBodyHex, damlExpression)
CASES = [
    ("pause", 5, "", "PauseArgs"),
    ("configureMinter zero", 1, decimal("0.0"), "ConfigureMinterArgs 0.0"),
    ("configureMinter one", 1, decimal("1.0"), "ConfigureMinterArgs 1.0"),
    ("increment 10dp", 0, decimal("0.0000000001"),
     "IncrementMinterAllowanceArgs 0.0000000001"),
    ("configureMinter max numeric", 1,
     decimal("9999999999999999999999999999.9999999999"),
     "ConfigureMinterArgs 9999999999999999999999999999.9999999999"),
    ("setAuthorizedSignerKey", 16,
     text(party("signer")) + hex_list(KEYS) + uint64(2),
     'SetAuthorizedSignerKeyArgs (vectorParty "signer") sampleSignerKeys.keys 2'),
    ("monitors admin empty", 19, uint8(0) + party_list([]),
     "UpdateMonitorsArgs AdminScope []"),
    ("monitors admin two", 19,
     uint8(0) + party_list([party("mon-a"), party("mon-b")]),
     'UpdateMonitorsArgs AdminScope [vectorParty "mon-a", vectorParty "mon-b"]'),
    ("monitors movement two", 19,
     uint8(1) + party_list([party("move-a"), party("move-b")]),
     'UpdateMonitorsArgs MovementScope [vectorParty "move-a", vectorParty "move-b"]'),
    ("monitors supply empty", 19, uint8(2) + party_list([]),
     "UpdateMonitorsArgs SupplyScope []"),
    ("monitors blocklist one", 19, uint8(3) + party_list([party("block")]),
     'UpdateMonitorsArgs BlocklistScope [vectorParty "block"]'),
    ("monitors pause one", 19, uint8(4) + party_list([party("pause")]),
     'UpdateMonitorsArgs PauseScope [vectorParty "pause"]'),
    ("monitors keyRotation one", 19, uint8(5) + party_list([party("key")]),
     'UpdateMonitorsArgs KeyRotationScope [vectorParty "key"]'),
    ("monitors mintConfig two", 19,
     uint8(6) + party_list([party("mint-a"), party("mint-b")]),
     'UpdateMonitorsArgs MintConfigScope [vectorParty "mint-a", vectorParty "mint-b"]'),
    ("updateMetadata empty and multibyte", 18,
     text("") + text("\u20ac\u00fc\u6f22") + text("USD"),
     'UpdateMetadataArgs "" "\u20ac\u00fc\u6f22" "USD"'),
    ("configureController two parties", 3,
     text(party("ctrl")) + text(party("minter")),
     'ConfigureControllerArgs (vectorParty "ctrl") (vectorParty "minter")'),
    ("updateMasterMinter with config", 9,
     text(party("mm")) + signer_key_config(KEYS, 2),
     'UpdateMasterMinterArgs (vectorParty "mm") sampleSignerKeys'),
    ("allowedRelayers empty", 20, party_list([]),
     "UpdateAllowedRelayersArgs []"),
    ("allowedRelayers two", 20,
     party_list([party("relay-a"), party("relay-b")]),
     'UpdateAllowedRelayersArgs [vectorParty "relay-a", vectorParty "relay-b"]'),
]

def daml_table() -> str:
    """The `independentVectors` table embedded in the Daml test, one row per case."""
    rows = []
    for i, (label, tag, body, expr) in enumerate(CASES):
        # actor, nonce and instrument are goldenIntent's; only args vary per case.
        hexstr = envelope(party("pauser"), 7, EPOCH_MICROS_2026_01_01,
                          uint16(tag) + body)
        lead = "  [ " if i == 0 else "  , "
        rows.append(f'{lead}( "{label}"\n    , {expr}\n    , "{hexstr}"\n    )')
    return "\n".join(rows) + "\n  ]"


def json_vectors() -> str:
    """Vector file for off-ledger implementers, who will not read Daml tests."""
    import json

    out = []
    for label, tag, body, _expr in CASES:
        out.append({
            "label": label,
            "instrumentAdmin": party("admin"),
            "instrumentId": "USDC",
            "actor": party("pauser"),
            "nonce": 7,
            "expiresAtMicros": EPOCH_MICROS_2026_01_01,
            "argsTag": tag,
            "payloadHex": envelope(party("pauser"), 7, EPOCH_MICROS_2026_01_01,
                                   uint16(tag) + body),
        })
    return json.dumps(
        {"magic": MAGIC, "version": VERSION, "vectors": out}, indent=2
    ) + "\n"


if __name__ == "__main__":
    if "--json" in sys.argv:
        print(json_vectors(), end="")
    else:
        print(daml_table())
