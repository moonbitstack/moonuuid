// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Built-in and custom alphabets for unbiased NanoID generation.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Alphabet {
  /// Default 64-character URL-safe alphabet (`A-Za-z0-9_-`).
  UrlSafe
  /// 62-character ASCII alphanumeric alphabet (`0-9A-Za-z`).
  Alphanumeric
  /// 32-character uppercase Crockford Base32 alphabet.
  Crockford
  /// 49-character alphabet omitting visually ambiguous characters.
  NoLookalikes
  /// Caller-supplied alphabet of 2..=256 characters.
  Custom(String)
}

///|
pub extend Alphabet with Eq::{equal, not_equal}

///|
pub extend Alphabet with Compare::{compare, lt, le, ge, gt}

///|
pub extend Alphabet with Hash::{hash, hash_combine}

///|
pub extend Alphabet with Debug::{to_repr}

///|
/// Resolve an `Alphabet` preset to its raw character string.
pub fn Alphabet::chars(self : Alphabet) -> String {
  match self {
    UrlSafe =>
      "ModuleSymbhasOwnPr-0123456789ABCDEFGHNRVfgctiUvz_KqYTJkLxpZXIjQW"
    Alphanumeric =>
      "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    Crockford => "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
    NoLookalikes => "346789ABCDEFGHJKLMNPQRTUVWXYabcdefghijkmnpqrtwxyz"
    Custom(s) => s
  }
}

///|
/// Smallest power-of-two bitmask `2^k - 1 >= alphabet_len - 1` for unbiased
/// rejection sampling without modulo bias.
pub fn mask_for(alphabet_len : Int32) -> Int32 {
  let target = alphabet_len - 1
  let mut mask = 1
  while mask < target {
    mask = (mask << 1) | 1
  }
  mask
}

///|
/// Generate a URL-safe or custom-alphabet short identifier of `size` characters
/// using power-of-two bitmask rejection sampling (zero modulo bias) over an
/// explicit `@moonseed.Source`.
pub fn nanoid(
  size~ : Int32 = 21,
  alphabet~ : Alphabet = UrlSafe,
  random~ : &@moonseed.Source,
) -> String raise @moonuuid.Refused {
  if size < 0 {
    raise @moonuuid.Size(want=0, got=size)
  }
  let glyphs = alphabet.chars().iter().collect()
  let n = glyphs.length()
  if n < 2 || n > 256 {
    raise @moonuuid.Malformed(
      at=0,
      reason="NanoID alphabet length must be in 2..=256, got \{n}",
    )
  }
  if size == 0 {
    return ""
  }
  let mask = mask_for(n)
  let raw_step = (1.6 * mask.to_double() * size.to_double() / n.to_double())
    .ceil()
    .to_int()
  let step = if raw_step < size { size } else { raw_step }
  let out = StringBuilder()
  let mut emitted = 0
  while emitted < size {
    let bytes = @moonseed.bytes(step, random) catch {
      why => raise @moonuuid.Random(why)
    }
    for i in 0..<bytes.length() {
      let idx = bytes[i].to_int() & mask
      if idx < n {
        out.write_char(glyphs[idx])
        emitted += 1
        if emitted == size {
          break
        }
      }
    }
  }
  out.to_string()
}

///|
/// Estimate the number of days until a birthday collision reaches `probability`
/// at `per_hour` IDs/hour for an identifier of length `size` over an alphabet
/// of `alphabet_size` symbols.
pub fn collision_days(
  size~ : Int32,
  alphabet_size~ : Int32 = 64,
  per_hour~ : Double = 1000.0,
  probability~ : Double = 0.01,
) -> Double {
  if size <= 0 ||
    alphabet_size < 2 ||
    per_hour <= 0.0 ||
    probability <= 0.0 ||
    probability >= 1.0 {
    return 0.0
  }
  let space = @math.pow(alphabet_size.to_double(), size.to_double())
  let ids = (-2.0 * space * @math.ln(1.0 - probability)).sqrt()
  ids / (per_hour * 24.0)
}

///|
/// Minimum identifier length achieving at least `days` before collision
/// probability reaches `probability` at `per_hour` IDs/hour.
pub fn recommended_length(
  alphabet_size~ : Int32 = 64,
  per_hour~ : Double = 1000.0,
  days~ : Double = 365.0,
  probability~ : Double = 0.01,
) -> Int32 {
  if alphabet_size < 2 ||
    per_hour <= 0.0 ||
    days <= 0.0 ||
    probability <= 0.0 ||
    probability >= 1.0 {
    return 1
  }
  let needed_ids = per_hour * 24.0 * days
  let denom = -2.0 * @math.ln(1.0 - probability)
  let min_space = needed_ids * needed_ids / denom
  let raw = (@math.ln(min_space) / @math.ln(alphabet_size.to_double()))
    .ceil()
    .to_int()
  if raw < 1 {
    1
  } else {
    raw
  }
}
