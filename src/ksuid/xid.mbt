// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A 96-bit compact sortable identifier compatible with Go `rs/xid`:
/// 4-byte big-endian Unix seconds, 3-byte machine ID, 2-byte PID, and 3-byte
/// monotonic counter, encoded as 20 lowercase Base32hex characters.
#derive(Eq, Compare, Hash, Debug)
struct Xid {
  w0 : UInt32
  w1 : UInt32
  w2 : UInt32
}

///|
pub extend Xid with Eq::{equal, not_equal}

///|
pub extend Xid with Compare::{compare, lt, le, ge, gt}

///|
pub extend Xid with Hash::{hash, hash_combine}

///|
pub extend Xid with Debug::{to_repr}

///|
let xid_hex_bytes : Bytes = b"0123456789abcdefghijklmnopqrstuv"

///|
/// The zero `Xid` (`00000000000000000000`).
pub let xid_nil : Xid = { w0: 0U, w1: 0U, w2: 0U, }

///|
/// The maximum 96-bit `Xid` (`vvvvvvvvvvvvvvvvvvvg`).
pub let xid_max : Xid = { w0: 0xFFFFFFFFU, w1: 0xFFFFFFFFU, w2: 0xFFFFFFFFU, }

///|
/// Build an `Xid` from explicit timestamp (Unix seconds), 24-bit `machine`,
/// 16-bit `pid`, and 24-bit `counter`.
pub fn Xid::make(
  unix_sec~ : Int64,
  machine~ : Int32,
  pid~ : Int32,
  counter~ : Int32,
) -> Xid raise @moonuuid.Refused {
  if unix_sec < 0L || unix_sec > 0xFFFFFFFFL {
    raise @moonuuid.Exceeded(reason="Xid timestamp out of 32-bit range")
  }
  if machine < 0 || machine > 0xFFFFFF {
    raise @moonuuid.Exceeded(reason="Xid machine ID out of 24-bit range")
  }
  if pid < 0 || pid > 0xFFFF {
    raise @moonuuid.Exceeded(reason="Xid pid out of 16-bit range")
  }
  if counter < 0 || counter > 0xFFFFFF {
    raise @moonuuid.Exceeded(reason="Xid counter out of 24-bit range")
  }
  let m = machine.reinterpret_as_uint()
  let p = pid.reinterpret_as_uint()
  let c = counter.reinterpret_as_uint()
  {
    w0: unix_sec.to_uint(),
    w1: (m << 8) | ((p >> 8) & 0xFFU),
    w2: ((p & 0xFFU) << 24) | c,
  }
}

///|
/// Construct an `Xid` from 12 big-endian wire bytes.
pub fn Xid::of_bytes(bytes : BytesView) -> Xid raise @moonuuid.Refused {
  if bytes.length() != 12 {
    raise @moonuuid.Size(want=12, got=bytes.length())
  }
  {
    w0: read_be_u32(bytes, 0),
    w1: read_be_u32(bytes, 4),
    w2: read_be_u32(bytes, 8),
  }
}

///|
/// Encode as 12 big-endian wire bytes.
pub fn Xid::bytes(self : Xid) -> Bytes {
  let words = [self.w0, self.w1, self.w2]
  Bytes::makei(12, i => (words[i / 4] >> (8 * (3 - i % 4))).to_byte())
}

///|
/// Embedded Unix timestamp in seconds.
pub fn Xid::timestamp_sec(self : Xid) -> Int64 {
  self.w0.to_uint64().reinterpret_as_int64()
}

///|
/// Embedded 24-bit machine identifier.
pub fn Xid::machine(self : Xid) -> Int32 {
  (self.w1 >> 8).reinterpret_as_int()
}

///|
/// Embedded 16-bit process identifier.
pub fn Xid::pid(self : Xid) -> Int32 {
  (((self.w1 & 0xFFU) << 8) | (self.w2 >> 24)).reinterpret_as_int()
}

///|
/// Embedded 24-bit sequence counter.
pub fn Xid::counter(self : Xid) -> Int32 {
  (self.w2 & 0xFFFFFFU).reinterpret_as_int()
}

///|
fn write_xid_into(id : Xid, dst : @slice.MutByteSlice) -> Unit {
  let hi = (id.w0.to_uint64() << 32) | id.w1.to_uint64()
  let lo = id.w2.to_uint64()
  for i in 0..<12 {
    dst[i] = xid_hex_bytes[((hi >> (59 - i * 5)) & 0x1FUL).to_int()]
  }
  dst[12] = xid_hex_bytes[(((hi & 0xFUL) << 1) | ((lo >> 31) & 1UL)).to_int()]
  for i in 13..<19 {
    dst[i] = xid_hex_bytes[((lo >> (26 - (i - 13) * 5)) & 0x1FUL).to_int()]
  }
  dst[19] = xid_hex_bytes[((lo & 1UL) << 4).to_int()]
}

///|
/// Write the 20-character lowercase Base32hex `Xid` directly into `dst`.
pub fn Xid::encode_into(
  self : Xid,
  dst : @slice.MutByteSlice,
) -> Int32 raise @moonuuid.Refused {
  if dst.length() < 20 {
    raise @moonuuid.Size(want=20, got=dst.length())
  }
  write_xid_into(self, dst)
  20
}

///|
fn xid_digit_val(c : Char) -> Int32 {
  if c >= '0' && c <= '9' {
    c.to_int() - 48
  } else if c >= 'a' && c <= 'v' {
    c.to_int() - 87
  } else {
    -1
  }
}

///|
/// Parse a 20-character lowercase Base32hex `Xid` string.
pub fn Xid::parse(text : StringView) -> Xid raise @moonuuid.Refused {
  let chars = text.iter().collect()
  if chars.length() != 20 {
    raise @moonuuid.Malformed(
      at=chars.length(),
      reason="Xid must be 20 characters, got \{chars.length()}",
    )
  }
  let v = FixedArray::make(20, 0UL)
  for i in 0..<20 {
    let d = xid_digit_val(chars[i])
    if d < 0 {
      raise @moonuuid.Malformed(
        at=i,
        reason="\{chars[i].to_string().escape()} is not a lowercase base32hex digit",
      )
    }
    v[i] = d.to_uint64()
  }
  if (v[19] & 0xFUL) != 0UL {
    raise @moonuuid.Malformed(
      at=19,
      reason="last Xid character has non-zero trailing padding bits",
    )
  }
  let mut hi = 0UL
  for i in 0..<12 {
    hi = (hi << 5) | v[i]
  }
  hi = (hi << 4) | (v[12] >> 1)
  let mut lo = (v[12] & 1UL) << 31
  for i in 13..<19 {
    lo = lo | (v[i] << (26 - (i - 13) * 5))
  }
  lo = lo | (v[19] >> 4)
  {
    w0: (hi >> 32).to_uint(),
    w1: (hi & 0xFFFFFFFFUL).to_uint(),
    w2: (lo & 0xFFFFFFFFUL).to_uint(),
  }
}

///|
pub impl Show for Xid with fn output(self, logger) {
  let buf = FixedArray::make(20, b'\x00')
  write_xid_into(self, @slice.MutByteSlice::of(buf))
  for i in 0..<20 {
    logger.write_char(buf[i].to_int().unsafe_to_char())
  }
}

///|
pub extend Xid with Show::{output, to_string}

///|
pub impl ToJson for Xid with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub impl @json.FromJson for Xid with fn from_json(json, path) {
  guard json is String(text) else {
    raise @json.JsonDecodeError((path, "an Xid is written as text"))
  }
  Xid::parse(text) catch {
    e => raise @json.JsonDecodeError((path, e.to_string()))
  }
}

///|
pub extend Xid with ToJson::{to_json}

///|
pub extend Xid with @json.FromJson::{from_json}

///|
pub impl @moonuuid.SortableId for Xid with fn as_bytes(self) {
  self.bytes()
}

///|
pub impl @moonuuid.SortableId for Xid with fn timestamp_ms(self) {
  Some(self.timestamp_sec() * 1000L)
}

///|
pub impl @moonuuid.SortableId for Xid with fn encode_text(self) {
  self.to_string()
}

///|
pub impl @moonuuid.SortableId for Xid with fn encode_into(self, dst) {
  Xid::encode_into(self, dst)
}

///|
/// Stateful `Xid` generator with 100% explicit clock, machine ID, PID, and
/// initial counter injection (zero implicit OS/host inspection).
struct XidGenerator {
  clock : () -> Int64
  machine : Int32
  pid : Int32
  mut counter : Int32
}

///|
/// Create an `XidGenerator`. `clock` returns Unix nanoseconds.
pub fn XidGenerator::new(
  clock~ : () -> Int64,
  machine~ : Int32,
  pid~ : Int32,
  start_counter~ : Int32 = 0,
) -> XidGenerator raise @moonuuid.Refused {
  if machine < 0 || machine > 0xFFFFFF {
    raise @moonuuid.Exceeded(reason="Xid machine ID out of 24-bit range")
  }
  if pid < 0 || pid > 0xFFFF {
    raise @moonuuid.Exceeded(reason="Xid pid out of 16-bit range")
  }
  { clock, machine, pid, counter: start_counter & 0xFFFFFF, }
}

///|
/// Create an `XidGenerator` seeding its initial 24-bit counter from `random`.
pub fn XidGenerator::from_random(
  clock~ : () -> Int64,
  machine~ : Int32,
  pid~ : Int32,
  random~ : &@moonseed.Source,
) -> XidGenerator raise @moonuuid.Refused {
  let b = @moonseed.bytes(3, random) catch {
    why => raise @moonuuid.Random(why)
  }
  let init = (b[0].to_int() << 16) | (b[1].to_int() << 8) | b[2].to_int()
  XidGenerator::new(clock~, machine~, pid~, start_counter=init)
}

///|
/// Emit the next `Xid`, advancing the 24-bit counter modulo 2^24.
pub fn XidGenerator::next(self : XidGenerator) -> Xid raise @moonuuid.Refused {
  let sec = (self.clock)() / 1_000_000_000L
  let c = self.counter
  self.counter = (self.counter + 1) & 0xFFFFFF
  Xid::make(unix_sec=sec, machine=self.machine, pid=self.pid, counter=c)
}
