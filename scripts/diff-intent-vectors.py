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

"""Compares two intent vector tables and names the vectors that differ.

A plain diff of the two blocks is correct but hard to act on: the payloads are
several hundred hex characters, so a one-byte change prints as two near-identical
walls of text and the reader has to find the label themselves. This reports which
vector drifted and which field of it.

Usage: diff-intent-vectors.py EXPECTED_TABLE ACTUAL_TABLE
Exits 0 when the tables match, 1 otherwise. Exits 2 when a table does not have
the shape this can parse, which the caller should report as a raw diff instead.
"""

import pathlib
import re
import sys

ROW_OPEN = re.compile(r'^  [\[,] \( "([^"]*)"$')
ROW_FIELD = re.compile(r"^    , (.*)$")
ROW_CLOSE = "    )"
TABLE_CLOSE = "  ]"


def parse(text: str):
    """Rows as (label, args, payload), or None if the block is not in the shape
    the generator emits. Deliberately strict: a shape this cannot read means the
    table was hand-edited into something the caller should diff raw."""
    lines = text.splitlines()
    if not lines or lines[-1] != TABLE_CLOSE:
        return None
    rows = []
    for i in range(0, len(lines) - 1, 4):
        chunk = lines[i:i + 4]
        if len(chunk) != 4 or chunk[3] != ROW_CLOSE:
            return None
        label = ROW_OPEN.match(chunk[0])
        args = ROW_FIELD.match(chunk[1])
        payload = ROW_FIELD.match(chunk[2])
        if not (label and args and payload):
            return None
        rows.append((label.group(1), args.group(1), payload.group(1).strip('"')))
    return rows


def payload_difference(expected: str, actual: str) -> str:
    """Where two payloads diverge, in bytes, with a window around it. Byte
    offsets match the field table in docs/intent-payload.md; hex offsets do
    not, which is why this reports bytes."""
    if len(expected) != len(actual):
        return (f"payload length differs: expected {len(expected) // 2} bytes, "
                f"found {len(actual) // 2}")
    index = next(i for i, (e, a) in enumerate(zip(expected, actual)) if e != a)
    byte = index // 2
    start = max(0, (byte - 6) * 2)
    end = (byte + 6) * 2
    lead = "..." if start else ""
    trail = "..." if end < len(expected) else ""
    return (f"payload differs at byte {byte}\n"
            f"        expected {lead}{expected[start:end]}{trail}\n"
            f"          actual {lead}{actual[start:end]}{trail}")


def report(expected, actual) -> list:
    findings = []
    expected_by_label = {label: row for label, *row in expected}
    actual_by_label = {}
    for label, *row in actual:
        if label in actual_by_label:
            findings.append(f'duplicated: "{label}" appears more than once')
        actual_by_label[label] = row

    for label in expected_by_label:
        if label not in actual_by_label:
            findings.append(f'missing: "{label}" is not in the table')
    for label in actual_by_label:
        if label not in expected_by_label:
            findings.append(f'unexpected: "{label}" is not a generated vector')

    for label, (args, payload) in expected_by_label.items():
        if label not in actual_by_label:
            continue
        actual_args, actual_payload = actual_by_label[label]
        if args != actual_args:
            findings.append(f'drifted: "{label}" args differ\n'
                            f"        expected {args}\n"
                            f"          actual {actual_args}")
        if payload != actual_payload:
            findings.append(f'drifted: "{label}" '
                            + payload_difference(payload, actual_payload))

    if not findings:
        # Same rows, so the only thing left is the order they appear in. Order is
        # not load bearing for the assertions, but it is for this check, which
        # compares the table against generator output.
        expected_order = [label for label, *_ in expected]
        actual_order = [label for label, *_ in actual]
        if expected_order != actual_order:
            position = next(i for i, (e, a)
                            in enumerate(zip(expected_order, actual_order))
                            if e != a)
            findings.append(f'reordered: expected "{expected_order[position]}" '
                            f'at position {position}, found "{actual_order[position]}"')
    return findings


def main() -> int:
    expected_text, actual_text = (
        pathlib.Path(path).read_text() for path in sys.argv[1:3]
    )
    expected, actual = parse(expected_text), parse(actual_text)
    if expected is None or actual is None:
        return 2
    findings = report(expected, actual)
    for finding in findings:
        print(f"  {finding}", file=sys.stderr)
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
