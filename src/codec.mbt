// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Text spelling produced by `Uuid::encode_into`.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Format {
  /// Canonical 36-byte lowercase hyphenated `8-4-4-4-12`.
  Hyphenated
  /// Compact 32-byte lowercase hexadecimal without hyphens.
  Simple
  /// 45-byte `urn:uuid:` prefix followed by canonical lowercase hyphenated text.
  Urn
  /// 38-byte `{8-4-4-4-12}` lowercase braced GUID text.
  Braced
  /// 22-byte unpadded URL-safe Base64 (RFC 4648 §5).
  Base64Url
  /// Variable-length Bitcoin Base58 (16..=22 bytes).
  Base58
}

///|
pub extend Format with Eq::{equal, not_equal}

///|
pub extend Format with Compare::{compare, lt, le, ge, gt}

///|
pub extend Format with Hash::{hash, hash_combine}

///|
pub extend Format with Debug::{to_repr}

///|
pub extend Format with ToJson::{to_json}

///|
pub extend Format with FromJson::{from_json}

///|
pub impl Show for Format with fn output(self, logger) {
  match self {
    Hyphenated => logger.write_string("Hyphenated")
    Simple => logger.write_string("Simple")
    Urn => logger.write_string("Urn")
    Braced => logger.write_string("Braced")
    Base64Url => logger.write_string("Base64Url")
    Base58 => logger.write_string("Base58")
  }
}

///|
pub extend Format with Show::{output, to_string}

///|
fn hex_nibble(n : UInt64) -> Byte {
  let v = (n & 0xFUL).to_int()
  (if v < 10 { 48 + v } else { 87 + v }).to_byte()
}

///|
fn write_hex_word(
  dst : @slice.MutByteSlice,
  offset : Int32,
  word : UInt64,
  start_nibble : Int32,
  count : Int32,
) -> Unit {
  for i in 0..<count {
    let shift = 4 * (15 - (start_nibble + i))
    dst[offset + i] = hex_nibble(word >> shift)
  }
}

///|
fn write_hyphenated(
  id : Uuid,
  dst : @slice.MutByteSlice,
  offset : Int32,
) -> Unit {
  write_hex_word(dst, offset, id.hi, 0, 8)
  dst[offset + 8] = b'-'
  write_hex_word(dst, offset + 9, id.hi, 8, 4)
  dst[offset + 13] = b'-'
  write_hex_word(dst, offset + 14, id.hi, 12, 4)
  dst[offset + 18] = b'-'
  write_hex_word(dst, offset + 19, id.lo, 0, 4)
  dst[offset + 23] = b'-'
  write_hex_word(dst, offset + 24, id.lo, 4, 12)
}

///|
fn copy_ascii_into(
  dst : @slice.MutByteSlice,
  src : Bytes,
) -> Int32 raise Refused {
  let n = src.length()
  if dst.length() < n {
    raise Size(want=n, got=dst.length())
  }
  for i in 0..<n {
    dst[i] = src[i]
  }
  n
}

///|
/// Write the identifier directly into a caller-provided mutable byte slice
/// without intermediate string allocation, returning the number of bytes
/// written.
pub fn Uuid::encode_into(
  self : Uuid,
  dst : @slice.MutByteSlice,
  format~ : Format = Hyphenated,
) -> Int32 raise Refused {
  match format {
    Hyphenated => {
      if dst.length() < 36 {
        raise Size(want=36, got=dst.length())
      }
      write_hyphenated(self, dst, 0)
      36
    }
    Simple => {
      if dst.length() < 32 {
        raise Size(want=32, got=dst.length())
      }
      write_hex_word(dst, 0, self.hi, 0, 16)
      write_hex_word(dst, 16, self.lo, 0, 16)
      32
    }
    Urn => {
      if dst.length() < 45 {
        raise Size(want=45, got=dst.length())
      }
      let prefix = b"urn:uuid:"
      for i in 0..<9 {
        dst[i] = prefix[i]
      }
      write_hyphenated(self, dst, 9)
      45
    }
    Braced => {
      if dst.length() < 38 {
        raise Size(want=38, got=dst.length())
      }
      dst[0] = b'{'
      write_hyphenated(self, dst, 1)
      dst[37] = b'}'
      38
    }
    Base64Url =>
      copy_ascii_into(
        dst,
        @base64.encode_bytes(self.bytes(), kind=Url, padding=false),
      )
    Base58 => copy_ascii_into(dst, @base58.encode_bytes(self.bytes()))
  }
}

///|
fn ascii_lower(b : Byte) -> Byte {
  if b >= b'A' && b <= b'Z' {
    (b.to_int() + 32).to_byte()
  } else {
    b
  }
}

///|
fn has_ascii_prefix(
  input : BytesView,
  start : Int32,
  end : Int32,
  prefix : Bytes,
) -> Bool {
  let n = prefix.length()
  if end - start < n {
    return false
  }
  for i in 0..<n {
    if ascii_lower(input[start + i]) != prefix[i] {
      return false
    }
  }
  true
}

///|
fn decode_hex_byte(b : Byte) -> Int32 {
  if b >= b'0' && b <= b'9' {
    b.to_int() - 48
  } else if b >= b'a' && b <= b'f' {
    b.to_int() - 87
  } else if b >= b'A' && b <= b'F' {
    b.to_int() - 55
  } else {
    -1
  }
}

///|
/// Parse any supported UUID spelling directly from UTF-8 bytes without
/// intermediate string decoding: canonical, compact hex, `{braced}`, or
/// `urn:uuid:` in any ASCII case.
pub fn parse_utf8(input : BytesView) -> Uuid raise Refused {
  let mut start = 0
  let mut end = input.length()
  if has_ascii_prefix(input, start, end, b"urn:") {
    start += 4
  }
  if has_ascii_prefix(input, start, end, b"uuid:") {
    start += 5
  }
  while start < end && input[start] == b'{' {
    start += 1
  }
  while end > start && input[end - 1] == b'}' {
    end -= 1
  }
  let mut hi = 0UL
  let mut lo = 0UL
  let mut count = 0
  for i in start..<end {
    let b = input[i]
    if b == b'-' {
      continue
    }
    if count == 32 {
      raise Malformed(at=i, reason="more than 32 hexadecimal digits")
    }
    let v = decode_hex_byte(b)
    if v < 0 {
      let label = if b.to_int() < 128 {
        b.to_int().unsafe_to_char().to_string().escape()
      } else {
        "byte 0x\{b.to_int()}"
      }
      raise Malformed(at=i, reason="\{label} is not a hexadecimal digit")
    }
    if count < 16 {
      hi = (hi << 4) | v.to_uint64()
    } else {
      lo = (lo << 4) | v.to_uint64()
    }
    count += 1
  }
  if count != 32 {
    raise Malformed(at=end, reason="\{count} hexadecimal digits, not 32")
  }
  Uuid::of_parts(hi, lo)
}

///|
/// Encode as a 22-character unpadded URL-safe Base64 string via `@moonbase`.
pub fn Uuid::to_base64url(self : Uuid) -> String {
  @base64.encode(self.bytes(), kind=Url, padding=false)
}

///|
/// Decode a 22-character unpadded URL-safe Base64 string back into a `Uuid`.
pub fn Uuid::of_base64url(text : StringView) -> Uuid raise Refused {
  if text.length() != 22 {
    raise Malformed(
      at=text.length(),
      reason="expected 22 base64url characters, got \{text.length()}",
    )
  }
  let bytes = @base64.decode(text, kind=Url, padding=false, strict=true) catch {
    @moonbase.Bad(at~, char~) =>
      raise Malformed(
        at~,
        reason="\{char.to_string().escape()} is not a base64url digit",
      )
    @moonbase.Truncated(at~) =>
      raise Malformed(at~, reason="truncated base64url")
    @moonbase.Padding(at~) => raise Malformed(at~, reason="unexpected padding")
    _ => raise Malformed(at=0, reason="invalid base64url")
  }
  Uuid::of_bytes(bytes)
}

///|
/// Encode in Bitcoin Base58 via `@moonbase`.
pub fn Uuid::to_base58(self : Uuid) -> String {
  @base58.encode(self.bytes())
}

///|
/// Decode a Bitcoin Base58 string back into a 16-byte `Uuid`.
pub fn Uuid::of_base58(text : StringView) -> Uuid raise Refused {
  if text.length() == 0 {
    raise Malformed(at=0, reason="empty base58 string")
  }
  let bytes = @base58.decode(text) catch {
    @moonbase.Bad(at~, char~) =>
      raise Malformed(
        at~,
        reason="\{char.to_string().escape()} is not a base58 digit",
      )
    _ => raise Malformed(at=0, reason="invalid base58")
  }
  Uuid::of_bytes(bytes)
}
