// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Stamping an RFC 9562 version nibble (1..8) into byte 6 round-trips cleanly.
pub fn law_version_stamp_roundtrip(
  b : Int32,
  v : Int32,
) -> Bool where {
  proof_require: b >= 0 && b <= 255 && v >= 1 && v <= 8,
  proof_ensure: res => res == true,
} {
  let stamped = b % 16 + v * 16
  stamped / 16 == v
}

///|
/// Stamping the RFC 9562 variant bits `10xxxxxx` into byte 8 yields variant 2.
pub fn law_variant_rfc_bits(
  b : Int32,
) -> Bool where {
  proof_require: b >= 0 && b <= 255,
  proof_ensure: res => res == true,
} {
  let stamped = b % 64 + 128
  stamped / 64 == 2
}
