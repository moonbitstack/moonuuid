// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Custom KSUID epoch (`1400000000`, 2014-05-13T16:53:20Z) matching Go
/// `segmentio/ksuid`.
pub let epoch : Int64 = 1_400_000_000L

///|
/// A 160-bit K-Sortable Unique Identifier (KSUID): 32-bit custom-epoch seconds
/// timestamp followed by a 128-bit random payload, encoded as a fixed
/// 27-character lexicographically sortable Base62 string.
#derive(Eq, Compare, Hash, Debug)
struct Ksuid {
  w0 : UInt32
  w1 : UInt32
  w2 : UInt32
  w3 : UInt32
  w4 : UInt32
}

///|
pub extend Ksuid with Eq::{equal, not_equal}

///|
pub extend Ksuid with Compare::{compare, lt, le, ge, gt}

///|
pub extend Ksuid with Hash::{hash, hash_combine}

///|
pub extend Ksuid with Debug::{to_repr}

///|
/// The zero KSUID (`000000000000000000000000000`).
pub let nil : Ksuid = { w0: 0U, w1: 0U, w2: 0U, w3: 0U, w4: 0U, }

///|
/// The maximum 160-bit KSUID (`aWgEPTl1tmebfsQzFP4bxwgy80V`).
pub let max : Ksuid = {
  w0: 0xFFFFFFFFU,
  w1: 0xFFFFFFFFU,
  w2: 0xFFFFFFFFU,
  w3: 0xFFFFFFFFU,
  w4: 0xFFFFFFFFU,
}

///|
fn read_be_u32(b : BytesView, off : Int32) -> UInt32 {
  (b[off].to_uint() << 24) |
  (b[off + 1].to_uint() << 16) |
  (b[off + 2].to_uint() << 8) |
  b[off + 3].to_uint()
}

///|
/// Build a `Ksuid` from a Unix seconds timestamp (`>= epoch`) and 16 payload
/// bytes.
pub fn Ksuid::make(
  unix_sec~ : Int64,
  payload : BytesView,
) -> Ksuid raise @moonuuid.Refused {
  let delta = unix_sec - epoch
  if delta < 0L || delta > 0xFFFFFFFFL {
    raise @moonuuid.Exceeded(
      reason="KSUID timestamp out of 32-bit epoch-relative range",
    )
  }
  if payload.length() != 16 {
    raise @moonuuid.Size(want=16, got=payload.length())
  }
  {
    w0: delta.to_uint(),
    w1: read_be_u32(payload, 0),
    w2: read_be_u32(payload, 4),
    w3: read_be_u32(payload, 8),
    w4: read_be_u32(payload, 12),
  }
}

///|
/// Generate a fresh `Ksuid` from an explicit Unix nanosecond clock and random
/// source.
pub fn Ksuid::generate(
  clock~ : () -> Int64,
  random~ : &@moonseed.Source,
) -> Ksuid raise @moonuuid.Refused {
  let unix_sec = clock() / 1_000_000_000L
  let payload = @moonseed.bytes(16, random) catch {
    why => raise @moonuuid.Random(why)
  }
  Ksuid::make(unix_sec~, payload)
}

///|
/// Construct from 20 big-endian wire bytes.
pub fn Ksuid::of_bytes(bytes : BytesView) -> Ksuid raise @moonuuid.Refused {
  if bytes.length() != 20 {
    raise @moonuuid.Size(want=20, got=bytes.length())
  }
  {
    w0: read_be_u32(bytes, 0),
    w1: read_be_u32(bytes, 4),
    w2: read_be_u32(bytes, 8),
    w3: read_be_u32(bytes, 12),
    w4: read_be_u32(bytes, 16),
  }
}

///|
/// Encode as 20 big-endian wire bytes.
pub fn Ksuid::bytes(self : Ksuid) -> Bytes {
  let words = [self.w0, self.w1, self.w2, self.w3, self.w4]
  Bytes::makei(20, i => (words[i / 4] >> (8 * (3 - i % 4))).to_byte())
}

///|
/// Raw 32-bit timestamp offset since `epoch`.
pub fn Ksuid::raw_timestamp(self : Ksuid) -> UInt32 {
  self.w0
}

///|
/// Embedded Unix timestamp in seconds (`raw_timestamp + epoch`).
pub fn Ksuid::timestamp_sec(self : Ksuid) -> Int64 {
  self.w0.to_uint64().reinterpret_as_int64() + epoch
}

///|
/// Embedded 16-byte random payload.
pub fn Ksuid::payload(self : Ksuid) -> Bytes {
  let words = [self.w1, self.w2, self.w3, self.w4]
  Bytes::makei(16, i => (words[i / 4] >> (8 * (3 - i % 4))).to_byte())
}

///|
fn write_ksuid_into(id : Ksuid, dst : @slice.MutByteSlice) -> Unit {
  let limbs = FixedArray::from_array([
    id.w0.to_uint64(),
    id.w1.to_uint64(),
    id.w2.to_uint64(),
    id.w3.to_uint64(),
    id.w4.to_uint64(),
  ])
  for pos = 26; pos >= 0; pos = pos - 1 {
    let mut rem = 0UL
    for j in 0..<5 {
      let acc = (rem << 32) | limbs[j]
      limbs[j] = acc / 62UL
      rem = acc % 62UL
    }
    dst[pos] = @base62.alphabet.char_of(rem.to_int()).to_int().to_byte()
  }
}

///|
/// Write the fixed 27-character Base62 KSUID directly into `dst`.
pub fn Ksuid::encode_into(
  self : Ksuid,
  dst : @slice.MutByteSlice,
) -> Int32 raise @moonuuid.Refused {
  if dst.length() < 27 {
    raise @moonuuid.Size(want=27, got=dst.length())
  }
  write_ksuid_into(self, dst)
  27
}

///|
/// Parse a fixed 27-character Base62 KSUID string.
pub fn Ksuid::parse(text : StringView) -> Ksuid raise @moonuuid.Refused {
  let chars = text.iter().collect()
  if chars.length() != 27 {
    raise @moonuuid.Malformed(
      at=chars.length(),
      reason="KSUID must be 27 characters, got \{chars.length()}",
    )
  }
  let limbs = FixedArray::make(5, 0UL)
  for i in 0..<27 {
    let v = match @base62.alphabet.value_of(chars[i]) {
      Some(d) => d.to_uint64()
      None =>
        raise @moonuuid.Malformed(
          at=i,
          reason="\{chars[i].to_string().escape()} is not a base62 digit",
        )
    }
    let mut carry = v
    for j = 4; j >= 0; j = j - 1 {
      let acc = limbs[j] * 62UL + carry
      limbs[j] = acc & 0xFFFFFFFFUL
      carry = acc >> 32
    }
    if carry != 0UL {
      raise @moonuuid.Malformed(at=i, reason="KSUID exceeds 160-bit maximum")
    }
  }
  {
    w0: limbs[0].to_uint(),
    w1: limbs[1].to_uint(),
    w2: limbs[2].to_uint(),
    w3: limbs[3].to_uint(),
    w4: limbs[4].to_uint(),
  }
}

///|
/// Parse a fixed 27-character Base62 KSUID string.
pub fn parse(text : StringView) -> Ksuid raise @moonuuid.Refused {
  Ksuid::parse(text)
}

///|
pub impl Show for Ksuid with fn output(self, logger) {
  let buf = FixedArray::make(27, b'\x00')
  write_ksuid_into(self, @slice.MutByteSlice::of(buf))
  for i in 0..<27 {
    logger.write_char(buf[i].to_int().unsafe_to_char())
  }
}

///|
pub extend Ksuid with Show::{output, to_string}

///|
pub impl ToJson for Ksuid with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub impl @json.FromJson for Ksuid with fn from_json(json, path) {
  guard json is String(text) else {
    raise @json.JsonDecodeError((path, "a KSUID is written as text"))
  }
  Ksuid::parse(text) catch {
    e => raise @json.JsonDecodeError((path, e.to_string()))
  }
}

///|
pub extend Ksuid with ToJson::{to_json}

///|
pub extend Ksuid with @json.FromJson::{from_json}

///|
pub impl @moonuuid.SortableId for Ksuid with fn as_bytes(self) {
  self.bytes()
}

///|
pub impl @moonuuid.SortableId for Ksuid with fn timestamp_ms(self) {
  Some(self.timestamp_sec() * 1000L)
}

///|
pub impl @moonuuid.SortableId for Ksuid with fn encode_text(self) {
  self.to_string()
}

///|
pub impl @moonuuid.SortableId for Ksuid with fn encode_into(self, dst) {
  Ksuid::encode_into(self, dst)
}
