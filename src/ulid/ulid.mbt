// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A 128-bit Universally Unique Lexicographically Sortable Identifier (ULID):
/// 48-bit Unix millisecond timestamp followed by 80 bits of randomness,
/// encoded as 26 uppercase Crockford Base32 characters.
#derive(Eq, Compare, Hash, Debug)
struct Ulid {
  hi : UInt64
  lo : UInt64
}

///|
let crockford_bytes : Bytes = b"0123456789ABCDEFGHJKMNPQRSTVWXYZ"

///|
let crockford_dec : FixedArray[Int32] = {
  let t = FixedArray::make(128, -1)
  for i in 0..<32 {
    let b = crockford_bytes[i].to_int()
    t[b] = i
    if b >= 65 && b <= 90 {
      t[b + 32] = i
    }
  }
  t[79] = 0
  t[111] = 0
  t[73] = 1
  t[105] = 1
  t[76] = 1
  t[108] = 1
  t
}

///|
/// The zero ULID (`00000000000000000000000000`).
pub let nil : Ulid = { hi: 0UL, lo: 0UL, }

///|
/// The maximum 128-bit ULID (`7ZZZZZZZZZZZZZZZZZZZZZZZZZ`).
pub let max : Ulid = { hi: 0xFFFFFFFFFFFFFFFFUL, lo: 0xFFFFFFFFFFFFFFFFUL, }

///|
/// Construct a ULID from its high and low 64-bit halves.
pub fn Ulid::of_parts(hi : UInt64, lo : UInt64) -> Ulid {
  { hi, lo, }
}

///|
/// Return the high and low 64-bit halves.
pub fn Ulid::parts(self : Ulid) -> (UInt64, UInt64) {
  (self.hi, self.lo)
}

///|
/// Whether this is the zero ULID.
pub fn Ulid::is_nil(self : Ulid) -> Bool {
  self == nil
}

///|
/// Whether this is the maximum ULID.
pub fn Ulid::is_max(self : Ulid) -> Bool {
  self == max
}

///|
/// Order-preserving O(1) conversion to a 128-bit `Uuid`.
pub fn Ulid::to_uuid(self : Ulid) -> @moonuuid.Uuid {
  @moonuuid.Uuid::of_parts(self.hi, self.lo)
}

///|
/// Order-preserving O(1) conversion from a 128-bit `Uuid`.
pub fn Ulid::of_uuid(id : @moonuuid.Uuid) -> Ulid {
  let (hi, lo) = id.parts()
  { hi, lo, }
}

///|
/// Build a ULID from a 48-bit Unix millisecond timestamp and 10 random bytes.
pub fn Ulid::make(
  millis~ : Int64,
  random : BytesView,
) -> Ulid raise @moonuuid.Refused {
  if millis < 0L || millis > 0xFFFFFFFFFFFFL {
    raise @moonuuid.Exceeded(reason="ULID timestamp out of 48-bit range")
  }
  if random.length() != 10 {
    raise @moonuuid.Size(want=10, got=random.length())
  }
  let r_hi = (random[0].to_uint64() << 8) | random[1].to_uint64()
  let mut lo = 0UL
  for i in 2..<10 {
    lo = (lo << 8) | random[i].to_uint64()
  }
  { hi: (millis.reinterpret_as_uint64() << 16) | r_hi, lo, }
}

///|
/// Construct from 16 big-endian bytes.
pub fn Ulid::of_bytes(bytes : BytesView) -> Ulid raise @moonuuid.Refused {
  Ulid::of_uuid(@moonuuid.Uuid::of_bytes(bytes))
}

///|
/// Encode as 16 big-endian bytes.
pub fn Ulid::bytes(self : Ulid) -> Bytes {
  self.to_uuid().bytes()
}

///|
/// Extract the embedded 48-bit Unix millisecond timestamp.
pub fn Ulid::timestamp_ms(self : Ulid) -> Int64 {
  (self.hi >> 16).reinterpret_as_int64()
}

///|
fn write_crockford_into(id : Ulid, dst : @slice.MutByteSlice) -> Unit {
  for i in 0..<26 {
    let bit = 125 - i * 5
    let v = if bit >= 64 {
      (id.hi >> (bit - 64)) & 0x1FUL
    } else if bit >= 60 {
      ((id.hi << (64 - bit)) | (id.lo >> bit)) & 0x1FUL
    } else {
      (id.lo >> bit) & 0x1FUL
    }
    dst[i] = crockford_bytes[v.to_int()]
  }
}

///|
/// Write the 26-character uppercase Crockford Base32 ULID directly into a
/// caller-supplied mutable byte slice.
pub fn Ulid::encode_into(
  self : Ulid,
  dst : @slice.MutByteSlice,
) -> Int32 raise @moonuuid.Refused {
  if dst.length() < 26 {
    raise @moonuuid.Size(want=26, got=dst.length())
  }
  write_crockford_into(self, dst)
  26
}

///|
/// Canonical 26-character uppercase Crockford Base32 string.
pub impl Show for Ulid with fn output(self, logger) {
  let buf = FixedArray::make(26, b'\x00')
  write_crockford_into(self, @slice.MutByteSlice::of(buf))
  for i in 0..<26 {
    logger.write_char(buf[i].to_int().unsafe_to_char())
  }
}

///|
pub extend Ulid with Show::{output, to_string}

///|
/// Parse a 26-character Crockford Base32 ULID (case-insensitive, aliasing
/// `I`/`L` to `1` and `O` to `0`, and rejecting first characters above `'7'`
/// that overflow 128 bits).
pub fn parse(text : StringView) -> Ulid raise @moonuuid.Refused {
  let cs = text.iter().collect()
  if cs.length() != 26 {
    raise @moonuuid.Malformed(
      at=cs.length(),
      reason="ULID must be 26 characters, got \{cs.length()}",
    )
  }
  let mut hi = 0UL
  let mut lo = 0UL
  for i in 0..<26 {
    let code = cs[i].to_int()
    let v = if code >= 0 && code < 128 { crockford_dec[code] } else { -1 }
    if v < 0 {
      raise @moonuuid.Malformed(
        at=i,
        reason="\{cs[i].to_string().escape()} is not a Crockford Base32 digit",
      )
    }
    if i == 0 && v > 7 {
      raise @moonuuid.Malformed(
        at=0,
        reason="first ULID character exceeds '7' (128-bit overflow)",
      )
    }
    hi = (hi << 5) | (lo >> 59)
    lo = (lo << 5) | v.to_uint64()
  }
  { hi, lo, }
}

///|
/// Parse a 26-character Crockford Base32 ULID.
pub fn Ulid::parse(text : StringView) -> Ulid raise @moonuuid.Refused {
  parse(text)
}

///|
pub impl ToJson for Ulid with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub impl @json.FromJson for Ulid with fn from_json(json, path) {
  guard json is String(text) else {
    raise @json.JsonDecodeError((path, "a ULID is written as text"))
  }
  parse(text) catch {
    e => raise @json.JsonDecodeError((path, e.to_string()))
  }
}

///|
pub impl @moonuuid.SortableId for Ulid with fn as_bytes(self) {
  self.bytes()
}

///|
pub impl @moonuuid.SortableId for Ulid with fn timestamp_ms(self) {
  Some(self.timestamp_ms())
}

///|
pub impl @moonuuid.SortableId for Ulid with fn encode_text(self) {
  self.to_string()
}

///|
pub impl @moonuuid.SortableId for Ulid with fn encode_into(self, dst) {
  Ulid::encode_into(self, dst)
}

///|
/// Monotonic ULID generator over an explicit nanosecond clock and random
/// source. Calls within the same millisecond increment the 80-bit random
/// payload by 1, raising `Refused::Exceeded` if all 80 bits overflow.
struct UlidGenerator {
  clock : () -> Int64
  random : &@moonseed.Source
  config : @moonuuid.GenConfig
  mut last_millis : Int64?
  mut last_nanos : Int64?
  mut last_rhi : UInt64
  mut last_lo : UInt64
}

///|
/// Create a monotonic ULID generator. `clock` returns Unix nanoseconds.
pub fn UlidGenerator::new(
  clock~ : () -> Int64,
  random~ : &@moonseed.Source,
  config~ : @moonuuid.GenConfig = @moonuuid.gen_config,
) -> UlidGenerator {
  {
    clock,
    random,
    config,
    last_millis: None,
    last_nanos: None,
    last_rhi: 0UL,
    last_lo: 0UL,
  }
}

///|
fn UlidGenerator::draw_random(
  self : UlidGenerator,
) -> (UInt64, UInt64) raise @moonuuid.Refused {
  let b = @moonseed.bytes(10, self.random) catch {
    why => raise @moonuuid.Random(why)
  }
  let r_hi = (b[0].to_uint64() << 8) | b[1].to_uint64()
  let mut lo = 0UL
  for i in 2..<10 {
    lo = (lo << 8) | b[i].to_uint64()
  }
  (r_hi, lo)
}

///|
fn UlidGenerator::increment_80(
  self : UlidGenerator,
) -> (UInt64, UInt64) raise @moonuuid.Refused {
  let next_lo = self.last_lo + 1UL
  let next_rhi = if next_lo == 0UL {
    self.last_rhi + 1UL
  } else {
    self.last_rhi
  }
  if next_rhi > 0xFFFFUL {
    raise @moonuuid.Exceeded(
      reason="ULID 80-bit monotonic payload overflow within millisecond",
    )
  }
  (next_rhi, next_lo)
}

///|
/// Emit the next strictly monotonic ULID.
pub fn UlidGenerator::next(
  self : UlidGenerator,
) -> Ulid raise @moonuuid.Refused {
  let now = (self.clock)()
  match (self.config.drift, self.last_nanos) {
    (Refuse(max_drift_ns), Some(prev_ns)) if now < prev_ns => {
      let drift_ns = prev_ns - now
      if drift_ns > max_drift_ns {
        raise @moonuuid.Exceeded(
          reason="ULID clock drifted back by \{drift_ns}ns (limit \{max_drift_ns}ns)",
        )
      }
    }
    _ => ()
  }
  let rem = now % 1_000_000L
  let mut millis = if rem < 0L {
    now / 1_000_000L - 1L
  } else {
    now / 1_000_000L
  }
  let (r_hi, lo) = match self.last_millis {
    Some(prev) if millis < prev =>
      match self.config.drift {
        StepForward => {
          millis = prev + 1L
          self.draw_random()
        }
        BorrowCounter | Refuse(_) => {
          millis = prev
          self.increment_80()
        }
      }
    Some(prev) if millis == prev => self.increment_80()
    _ => self.draw_random()
  }
  if millis < 0L || millis > 0xFFFFFFFFFFFFL {
    raise @moonuuid.Exceeded(reason="ULID timestamp out of 48-bit range")
  }
  self.last_millis = Some(millis)
  self.last_rhi = r_hi
  self.last_lo = lo
  match self.last_nanos {
    Some(prev_ns) if now <= prev_ns => ()
    _ => self.last_nanos = Some(now)
  }
  { hi: (millis.reinterpret_as_uint64() << 16) | r_hi, lo, }
}
