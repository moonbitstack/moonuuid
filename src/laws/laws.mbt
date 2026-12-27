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

///|
/// Bounding the first Crockford Base32 ULID digit to `0..=7` keeps the top
/// byte within `0..=255` with exact 3+5 bit round-trip and zero 128-bit
/// overflow.
pub fn law_ulid_first_char_no_overflow(
  d0 : Int32,
  d1 : Int32,
) -> Bool where {
  proof_require: d0 >= 0 && d0 <= 7 && d1 >= 0 && d1 <= 31,
  proof_ensure: res => res == true,
} {
  let top_byte = d0 * 32 + d1
  top_byte >= 0 && top_byte <= 255 && top_byte / 32 == d0 && top_byte % 32 == d1
}

///|
/// Monotonic Base32 ASCII encoding preserves big-endian unsigned numeric order
/// as lexicographic character order across adjacent 5-bit digits.
pub fn law_base32_lex_order_isomorphic(
  a_hi : Int32,
  a_lo : Int32,
  b_hi : Int32,
  b_lo : Int32,
) -> Bool where {
  proof_require: a_hi >= 0 &&
  a_hi <= 31 &&
  a_lo >= 0 &&
  a_lo <= 31 &&
  b_hi >= 0 &&
  b_hi <= 31 &&
  b_lo >= 0 &&
  b_lo <= 31,
  proof_ensure: res => res == true,
} {
  let num_lt = a_hi * 32 + a_lo < b_hi * 32 + b_lo
  let c_ahi = if a_hi < 10 { 48 + a_hi } else { 55 + a_hi }
  let c_alo = if a_lo < 10 { 48 + a_lo } else { 55 + a_lo }
  let c_bhi = if b_hi < 10 { 48 + b_hi } else { 55 + b_hi }
  let c_blo = if b_lo < 10 { 48 + b_lo } else { 55 + b_lo }
  let lex_lt = c_ahi < c_bhi || (c_ahi == c_bhi && c_alo < c_blo)
  (num_lt && lex_lt) || (!num_lt && !lex_lt)
}

///|
/// Any valid 63-bit FlakeLayout partitions bit positions `[0, 63)` into three
/// pairwise-disjoint segments leaving sign bit 63 strictly clear.
pub fn law_flake_layout_non_negative_disjoint(
  time_bits : Int32,
  node_bits : Int32,
  seq_bits : Int32,
) -> Bool where {
  proof_require: time_bits >= 1 &&
  node_bits >= 0 &&
  seq_bits >= 1 &&
  time_bits + node_bits + seq_bits == 63,
  proof_ensure: res => res == true,
} {
  let seq_end = seq_bits
  let node_end = seq_end + node_bits
  let time_end = node_end + time_bits
  let alt_node_end = node_bits
  let alt_seq_end = alt_node_end + seq_bits
  let alt_time_end = alt_seq_end + time_bits
  0 < seq_end &&
  seq_end <= node_end &&
  node_end < time_end &&
  time_end == 63 &&
  0 <= alt_node_end &&
  alt_node_end < alt_seq_end &&
  alt_seq_end < alt_time_end &&
  alt_time_end == 63
}

///|
/// NanoID power-of-two bitmask rejection sampling covers every symbol index in
/// `[0, alphabet_len)` with strictly `< 50%` rejection and guaranteed in-bounds
/// accepted samples.
pub fn law_nanoid_mask_unbiased_bound(
  alphabet_len : Int32,
  mask : Int32,
  sample : Int32,
) -> Bool where {
  proof_require: alphabet_len >= 2 &&
  alphabet_len <= 256 &&
  mask >= alphabet_len - 1 &&
  mask < 2 * alphabet_len - 1 &&
  mask <= 255 &&
  sample >= 0 &&
  sample <= mask,
  proof_ensure: res => res == true,
} {
  let covers_all = alphabet_len - 1 <= mask
  let bounded_reject = mask + 1 < 2 * alphabet_len
  let accepted_safe = !(sample < alphabet_len) ||
    (sample >= 0 && sample < alphabet_len)
  covers_all && bounded_reject && accepted_safe
}

///|
/// UUIDv7 monotonic generator state transition strictly advances `(ms, counter)`
/// under forward clocks, same-millisecond bursts, counter wrap, and backward
/// clock jumps.
pub fn law_v7_generator_monotonic(
  prev_ms : Int32,
  prev_ctr : Int32,
  cur_ms : Int32,
  max_ctr : Int32,
  fresh_ctr : Int32,
) -> Bool where {
  proof_require: prev_ms >= 0 &&
  prev_ms <= 1000000000 &&
  cur_ms >= 0 &&
  cur_ms <= 1000000000 &&
  max_ctr >= 1 &&
  max_ctr <= 1000000000 &&
  prev_ctr >= 0 &&
  prev_ctr <= max_ctr &&
  fresh_ctr >= 0 &&
  fresh_ctr <= max_ctr,
  proof_ensure: res => res == true,
} {
  let next_ms = if cur_ms > prev_ms {
    cur_ms
  } else if prev_ctr < max_ctr {
    prev_ms
  } else {
    prev_ms + 1
  }
  let next_ctr = if cur_ms > prev_ms {
    fresh_ctr
  } else if prev_ctr < max_ctr {
    prev_ctr + 1
  } else {
    fresh_ctr
  }
  next_ms > prev_ms || (next_ms == prev_ms && next_ctr > prev_ctr)
}
