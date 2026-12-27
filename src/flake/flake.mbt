// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A 64-bit non-negative time-ordered identifier governed by a `FlakeLayout`.
#derive(Debug)
struct Flake {
  raw : Int64
  layout : FlakeLayout
}

///|
pub impl Eq for Flake with fn equal(self, other) {
  self.raw == other.raw
}

///|
pub impl Compare for Flake with fn compare(self, other) {
  self.raw.compare(other.raw)
}

///|
pub impl Hash for Flake with fn hash_combine(self, hasher) {
  Hash::hash_combine(self.raw, hasher)
}

///|
let tsid_bytes : Bytes = b"0123456789ABCDEFGHJKMNPQRSTVWXYZ"

///|
let tsid_dec : FixedArray[Int32] = {
  let t = FixedArray::make(128, -1)
  for i in 0..<32 {
    let b = tsid_bytes[i].to_int()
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
/// Wrap a non-negative 64-bit integer using `layout` (defaults to `snowflake`).
pub fn Flake::of_int64(
  value : Int64,
  layout~ : FlakeLayout = snowflake,
) -> Flake raise @moonuuid.Refused {
  if value < 0L {
    raise @moonuuid.Malformed(
      at=0,
      reason="flake integer must be non-negative (sign bit 0)",
    )
  }
  { raw: value, layout, }
}

///|
/// Construct directly from `(ticks, node, seq)` under `layout`.
pub fn Flake::of_parts(
  ticks~ : Int64,
  node~ : Int64,
  seq~ : Int64,
  layout~ : FlakeLayout = snowflake,
) -> Flake raise @moonuuid.Refused {
  { raw: layout.pack(ticks~, node~, seq~), layout, }
}

///|
/// Underlying non-negative 64-bit integer.
pub fn Flake::to_int64(self : Flake) -> Int64 {
  self.raw
}

///|
/// Bitfield layout associated with this flake identifier.
pub fn Flake::layout(self : Flake) -> FlakeLayout {
  self.layout
}

///|
/// Reconstruct the embedded Unix timestamp in milliseconds.
pub fn Flake::timestamp_ms(self : Flake) -> Int64 {
  let (ticks, _, _) = self.layout.unpack(self.raw)
  self.layout.epoch_ms() + ticks * self.layout.unit_ms()
}

///|
/// Extract the node/machine identifier.
pub fn Flake::node(self : Flake) -> Int64 {
  let (_, node, _) = self.layout.unpack(self.raw)
  node
}

///|
/// Extract the per-tick sequence number.
pub fn Flake::sequence(self : Flake) -> Int64 {
  let (_, _, seq) = self.layout.unpack(self.raw)
  seq
}

///|
/// Big-endian 8-byte wire representation.
pub fn Flake::bytes(self : Flake) -> Bytes {
  let u = self.raw.reinterpret_as_uint64()
  Bytes::makei(8, i => (u >> (8 * (7 - i))).to_byte())
}

///|
/// Read an 8-byte big-endian flake identifier.
pub fn Flake::of_bytes(
  bytes : BytesView,
  layout~ : FlakeLayout = snowflake,
) -> Flake raise @moonuuid.Refused {
  if bytes.length() != 8 {
    raise @moonuuid.Size(want=8, got=bytes.length())
  }
  let mut u = 0UL
  for i in 0..<8 {
    u = (u << 8) | bytes[i].to_uint64()
  }
  Flake::of_int64(u.reinterpret_as_int64(), layout~)
}

///|
fn write_tsid_into(raw : Int64, dst : @slice.MutByteSlice) -> Unit {
  let u = raw.reinterpret_as_uint64()
  for i in 0..<13 {
    dst[i] = tsid_bytes[((u >> (60 - i * 5)) & 0x1FUL).to_int()]
  }
}

///|
/// Write the 13-character uppercase Crockford Base32 TSID directly into `dst`.
pub fn Flake::encode_into(
  self : Flake,
  dst : @slice.MutByteSlice,
) -> Int32 raise @moonuuid.Refused {
  if dst.length() < 13 {
    raise @moonuuid.Size(want=13, got=dst.length())
  }
  write_tsid_into(self.raw, dst)
  13
}

///|
/// Encode as a fixed 13-character uppercase Crockford Base32 TSID string whose
/// lexicographic order matches `to_int64()`.
pub fn Flake::to_tsid_string(self : Flake) -> String {
  let buf = FixedArray::make(13, b'\x00')
  write_tsid_into(self.raw, @slice.MutByteSlice::of(buf))
  let out = StringBuilder()
  for i in 0..<13 {
    out.write_char(buf[i].to_int().unsafe_to_char())
  }
  out.to_string()
}

///|
/// Parse a 13-character Crockford Base32 TSID string into a `Flake`.
pub fn Flake::of_tsid_string(
  text : StringView,
  layout~ : FlakeLayout = tsid,
) -> Flake raise @moonuuid.Refused {
  let cs = text.iter().collect()
  if cs.length() != 13 {
    raise @moonuuid.Malformed(
      at=cs.length(),
      reason="TSID must be 13 characters, got \{cs.length()}",
    )
  }
  let mut u = 0UL
  for i in 0..<13 {
    let code = cs[i].to_int()
    let v = if code >= 0 && code < 128 { tsid_dec[code] } else { -1 }
    if v < 0 {
      raise @moonuuid.Malformed(
        at=i,
        reason="\{cs[i].to_string().escape()} is not a Crockford Base32 digit",
      )
    }
    if i == 0 && v > 7 {
      raise @moonuuid.Malformed(
        at=0,
        reason="first TSID character exceeds '7' (signed 64-bit overflow)",
      )
    }
    u = (u << 5) | v.to_uint64()
  }
  Flake::of_int64(u.reinterpret_as_int64(), layout~)
}

///|
/// Encode as a compact Base62 integer string via `@moonbase`.
pub fn Flake::to_base62(self : Flake) -> String {
  @base62.encode_int(self.raw.reinterpret_as_uint64())
}

///|
/// Decode a Base62 integer string into a `Flake`.
pub fn Flake::of_base62(
  text : StringView,
  layout~ : FlakeLayout = snowflake,
) -> Flake raise @moonuuid.Refused {
  if text.length() == 0 {
    raise @moonuuid.Malformed(at=0, reason="empty base62 flake string")
  }
  let u = @base62.decode_int(text) catch {
    @moonbase.Bad(at~, char~) =>
      raise @moonuuid.Malformed(
        at~,
        reason="\{char.to_string().escape()} is not a base62 digit",
      )
    _ => raise @moonuuid.Malformed(at=0, reason="invalid base62 flake")
  }
  Flake::of_int64(u.reinterpret_as_int64(), layout~)
}

///|
pub impl Show for Flake with fn output(self, logger) {
  logger.write_string(self.to_tsid_string())
}

///|
pub extend Flake with Show::{output, to_string}

///|
pub impl ToJson for Flake with fn to_json(self) {
  Json::string(self.to_tsid_string())
}

///|
pub impl @json.FromJson for Flake with fn from_json(json, path) {
  guard json is String(text) else {
    raise @json.JsonDecodeError((path, "a Flake is written as TSID text"))
  }
  Flake::of_tsid_string(text) catch {
    e => raise @json.JsonDecodeError((path, e.to_string()))
  }
}

///|
pub impl @moonuuid.SortableId for Flake with fn as_bytes(self) {
  self.bytes()
}

///|
pub impl @moonuuid.SortableId for Flake with fn timestamp_ms(self) {
  Some(self.timestamp_ms())
}

///|
pub impl @moonuuid.SortableId for Flake with fn encode_text(self) {
  self.to_tsid_string()
}

///|
pub impl @moonuuid.SortableId for Flake with fn encode_into(self, dst) {
  Flake::encode_into(self, dst)
}

///|
/// Monotonic 64-bit flake generator driven by an explicit nanosecond clock,
/// static node ID, `FlakeLayout`, and `@moonuuid.GenConfig` drift policy.
struct FlakeGenerator {
  clock : () -> Int64
  node : Int64
  layout : FlakeLayout
  config : @moonuuid.GenConfig
  mut last_ticks : Int64?
  mut last_nanos : Int64?
  mut last_seq : Int64
}

///|
/// Create a monotonic `FlakeGenerator`. `clock` returns Unix nanoseconds.
pub fn FlakeGenerator::new(
  clock~ : () -> Int64,
  node~ : Int64,
  layout~ : FlakeLayout = snowflake,
  config~ : @moonuuid.GenConfig = @moonuuid.gen_config,
) -> FlakeGenerator raise @moonuuid.Refused {
  if node < 0L || node > layout.max_node() {
    raise @moonuuid.Exceeded(
      reason="flake node \{node} exceeds layout maximum \{layout.max_node()}",
    )
  }
  {
    clock,
    node,
    layout,
    config,
    last_ticks: None,
    last_nanos: None,
    last_seq: 0L,
  }
}

///|
/// Generate the next strictly increasing non-negative 64-bit `Flake`.
pub fn FlakeGenerator::next(
  self : FlakeGenerator,
) -> Flake raise @moonuuid.Refused {
  let now = (self.clock)()
  match (self.config.drift, self.last_nanos) {
    (Refuse(max_drift_ns), Some(prev_ns)) if now < prev_ns => {
      let drift_ns = prev_ns - now
      if drift_ns > max_drift_ns {
        raise @moonuuid.Exceeded(
          reason="flake clock drifted back by \{drift_ns}ns (limit \{max_drift_ns}ns)",
        )
      }
    }
    _ => ()
  }
  let rem = now % 1_000_000L
  let now_ms = if rem < 0L { now / 1_000_000L - 1L } else { now / 1_000_000L }
  let delta_ms = now_ms - self.layout.epoch_ms()
  if delta_ms < 0L {
    raise @moonuuid.Exceeded(reason="clock timestamp precedes flake epoch")
  }
  let mut ticks = delta_ms / self.layout.unit_ms()
  let mut seq = 0L
  match self.last_ticks {
    Some(prev) if ticks < prev =>
      match self.config.drift {
        StepForward => ticks = prev + 1L
        BorrowCounter | Refuse(_) => {
          ticks = prev
          seq = self.last_seq + 1L
        }
      }
    Some(prev) if ticks == prev => seq = self.last_seq + 1L
    _ => ()
  }
  if seq > self.layout.max_seq() {
    if self.config.strict_overflow {
      raise @moonuuid.Exceeded(reason="flake sequence overflow within tick")
    }
    ticks += 1L
    seq = 0L
  }
  let raw = self.layout.pack(ticks~, node=self.node, seq~)
  self.last_ticks = Some(ticks)
  self.last_seq = seq
  match self.last_nanos {
    Some(prev_ns) if now <= prev_ns => ()
    _ => self.last_nanos = Some(now)
  }
  { raw, layout: self.layout, }
}
