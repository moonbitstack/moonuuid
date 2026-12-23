// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "uuid stamp laws" {
  assert_true(@laws.law_version_stamp_roundtrip(0xAB, 4))
  assert_true(@laws.law_version_stamp_roundtrip(0xFF, 7))
  assert_true(@laws.law_variant_rfc_bits(0x3F))
}
