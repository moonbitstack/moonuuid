// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Anti-enumeration, collision-resistant Cuid2 generator combining an explicit
/// nanosecond clock, monotonic counter, caller-supplied fingerprint, and fresh
/// entropy through SHA-3-512. Every emitted identifier starts with `[a-z]` and
/// continues with lowercase base36 (`0-9a-z`).
struct Cuid2Generator {
  clock : () -> Int64
  random : &@moonseed.Source
  fingerprint : Bytes
  length : Int32
  mut counter : Int64
}

///|
let base36_chars : Bytes = b"0123456789abcdefghijklmnopqrstuvwxyz"

///|
/// Create a `Cuid2Generator`. `length` must be in `2..=32` (default `24`).
/// `clock` returns Unix nanoseconds; `fingerprint` is caller-provided host or
/// worker metadata (zero implicit OS probing).
pub fn Cuid2Generator::new(
  clock~ : () -> Int64,
  random~ : &@moonseed.Source,
  fingerprint~ : String = "",
  length~ : Int32 = 24,
  start_counter? : Int64,
) -> Cuid2Generator raise @moonuuid.Refused {
  if length < 2 || length > 32 {
    raise @moonuuid.Malformed(
      at=0,
      reason="Cuid2 length must be in 2..=32, got \{length}",
    )
  }
  let counter = match start_counter {
    Some(c) => c
    None => {
      let b = @moonseed.bytes(4, random) catch {
        why => raise @moonuuid.Random(why)
      }
      ((b[0].to_uint64() << 24) |
      (b[1].to_uint64() << 16) |
      (b[2].to_uint64() << 8) |
      b[3].to_uint64()).reinterpret_as_int64()
    }
  }
  let fp_bytes = Bytes::makei(fingerprint.length(), i => {
    fingerprint[i].to_int().to_byte()
  })
  { clock, random, fingerprint: fp_bytes, length, counter, }
}

///|
fn i64_be_bytes(v : Int64) -> Bytes {
  let u = v.reinterpret_as_uint64()
  Bytes::makei(8, i => (u >> (8 * (7 - i))).to_byte())
}

///|
fn draw_letter(random : &@moonseed.Source) -> Char raise @moonuuid.Refused {
  while true {
    let b = @moonseed.bytes(4, random) catch {
      why => raise @moonuuid.Random(why)
    }
    for i in 0..<4 {
      let idx = b[i].to_int() & 31
      if idx < 26 {
        return (97 + idx).unsafe_to_char()
      }
    }
  }
  'a'
}

///|
fn digest_to_base36(digest : Bytes) -> String {
  let num = FixedArray::makei(digest.length(), i => digest[i].to_int())
  let digits : Array[Char] = []
  let mut has_nonzero = true
  while has_nonzero {
    let mut rem = 0
    has_nonzero = false
    for i in 0..<num.length() {
      let acc = (rem << 8) | num[i]
      let q = acc / 36
      rem = acc % 36
      num[i] = q
      if q != 0 {
        has_nonzero = true
      }
    }
    digits.push(base36_chars[rem].to_int().unsafe_to_char())
  }
  let out = StringBuilder()
  for i = digits.length() - 1; i >= 0; i = i - 1 {
    out.write_char(digits[i])
  }
  out.to_string()
}

///|
/// Emit the next Cuid2 string starting with `[a-z]` followed by `length - 1`
/// lowercase base36 characters derived from SHA-3-512.
pub fn Cuid2Generator::next(
  self : Cuid2Generator,
) -> String raise @moonuuid.Refused {
  let first = draw_letter(self.random)
  let now = (self.clock)()
  let ctr = self.counter
  self.counter = self.counter + 1L
  let salt = @moonseed.bytes(self.length, self.random) catch {
    why => raise @moonuuid.Random(why)
  }
  let h = @sha3.Hasher::new(kind=Sha3_512)
  h.write(i64_be_bytes(now))
  h.write(salt)
  h.write(i64_be_bytes(ctr))
  h.write(self.fingerprint)
  let body = digest_to_base36(h.finish())
  let need = self.length - 1
  let out = StringBuilder()
  out.write_char(first)
  let start = if body.length() > need { 1 } else { 0 }
  let chars = body.iter().collect()
  for i in 0..<need {
    let idx = start + i
    if idx < chars.length() {
      out.write_char(chars[idx])
    } else {
      out.write_char('0')
    }
  }
  out.to_string()
}

///|
/// Validate whether `text` matches Cuid2 syntax: length in `min_len..=max_len`,
/// leading `[a-z]`, and remaining characters in `[0-9a-z]`.
pub fn is_cuid(
  text : StringView,
  min_len~ : Int32 = 2,
  max_len~ : Int32 = 32,
) -> Bool {
  let chars = text.iter().collect()
  let n = chars.length()
  if n < min_len || n > max_len {
    return false
  }
  let c0 = chars[0]
  if !(c0 >= 'a' && c0 <= 'z') {
    return false
  }
  for i in 1..<n {
    let c = chars[i]
    let ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z')
    if !ok {
      return false
    }
  }
  true
}
