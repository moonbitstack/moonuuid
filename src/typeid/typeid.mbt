// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
using @moonuuid {type Uuid, type Refused, type Generator, trait SortableId}

///|
using @slice {type MutByteSlice}

///|
/// Open contract binding a zero-size phantom tag type to its static TypeID
/// prefix (for example `enum UserTag {}` returning `"user"`).
pub(open) trait IdPrefix {
  /// Static lowercase prefix matching `[a-z]+(_[a-z]+)*` (<= 63 chars) or `""`.
  fn prefix() -> String
}

///|
let b32_chars : Bytes = b"0123456789abcdefghjkmnpqrstvwxyz"

///|
fn b32_val(c : Char) -> Int32 {
  if c >= '0' && c <= '9' {
    return c.to_int() - 48
  }
  if c < 'a' || c > 'z' || c == 'i' || c == 'l' || c == 'o' || c == 'u' {
    return -1
  }
  let raw = c.to_int() - 97
  let skip = (if c > 'i' { 1 } else { 0 }) +
    (if c > 'l' { 1 } else { 0 }) +
    (if c > 'o' { 1 } else { 0 }) +
    (if c > 'u' { 1 } else { 0 })
  10 + raw - skip
}

///|
/// Validate a TypeID prefix against `[a-z]+(_[a-z]+)*` (<= 63 chars) or `""`.
pub fn validate_prefix(prefix : StringView) -> Unit raise Refused {
  let cs = prefix.iter().collect()
  let n = cs.length()
  if n == 0 {
    return
  }
  if n > 63 {
    raise @moonuuid.Malformed(at=63, reason="TypeID prefix exceeds 63 chars")
  }
  let mut under = false
  for i in 0..<n {
    let c = cs[i]
    if c == '_' {
      if i == 0 || i == n - 1 || under {
        raise @moonuuid.Malformed(at=i, reason="invalid '_' in TypeID prefix")
      }
      under = true
    } else if c >= 'a' && c <= 'z' {
      under = false
    } else {
      raise @moonuuid.Malformed(at=i, reason="invalid char in TypeID prefix")
    }
  }
}

///|
fn encode_into_buf(
  p : String,
  u : Uuid,
  dst : MutByteSlice,
) -> Int32 raise Refused {
  let plen = p.length()
  let total = if plen == 0 { 26 } else { plen + 27 }
  if dst.length() < total {
    raise @moonuuid.Size(want=total, got=dst.length())
  }
  let mut off = 0
  if plen > 0 {
    for c in p.iter() {
      dst[off] = c.to_int().to_byte()
      off += 1
    }
    dst[off] = b'_'
    off += 1
  }
  let (hi, lo) = u.parts()
  for i in 0..<26 {
    let bit = 125 - i * 5
    let v = if bit >= 64 {
      (hi >> (bit - 64)) & 0x1FUL
    } else if bit >= 60 {
      ((hi << (64 - bit)) | (lo >> bit)) & 0x1FUL
    } else {
      (lo >> bit) & 0x1FUL
    }
    dst[off + i] = b32_chars[v.to_int()]
  }
  total
}

///|
fn format_id(p : String, u : Uuid) -> String {
  let total = if p.length() == 0 { 26 } else { p.length() + 27 }
  let buf = FixedArray::make(total, b'\x00')
  ignore(encode_into_buf(p, u, MutByteSlice::of(buf))) catch {
    _ => ()
  }
  let out = StringBuilder()
  for i in 0..<total {
    out.write_char(buf[i].to_int().unsafe_to_char())
  }
  out.to_string()
}

///|
/// Dynamically prefixed TypeID (v0.3) combining a lowercase entity prefix with
/// a 26-character lowercase Base32 UUID suffix.
#derive(Eq, Compare, Hash, Debug)
struct TypeId {
  prefix : String
  uuid : Uuid
}

///|
/// Build a `TypeId` from a validated prefix and an existing `Uuid`.
pub fn TypeId::of_uuid(
  prefix : StringView,
  uuid : Uuid,
) -> TypeId raise Refused {
  validate_prefix(prefix)
  { prefix: prefix.to_owned(), uuid, }
}

///|
/// Generate a fresh time-ordered UUIDv7 `TypeId` with `prefix`.
pub fn TypeId::new(
  prefix : StringView,
  gen : Generator,
) -> TypeId raise Refused {
  TypeId::of_uuid(prefix, gen.v7())
}

///|
/// Parse a TypeID v0.3 string (`<prefix>_<26-char-suffix>` or `<26-char-suffix>`).
pub fn parse(text : StringView) -> TypeId raise Refused {
  let cs = text.iter().collect()
  let n = cs.length()
  let mut sep = -1
  for i in 0..<n {
    if cs[i] == '_' {
      sep = i
    }
  }
  if sep == 0 {
    raise @moonuuid.Malformed(at=0, reason="TypeID separator with empty prefix")
  }
  let (prefix, start) = if sep > 0 {
    let p = String::from_array(cs[0:sep])
    validate_prefix(p)
    (p, sep + 1)
  } else {
    ("", 0)
  }
  if n - start != 26 {
    raise @moonuuid.Malformed(at=n, reason="TypeID suffix must be 26 chars")
  }
  let mut hi = 0UL
  let mut lo = 0UL
  for i in 0..<26 {
    let v = b32_val(cs[start + i])
    if v < 0 {
      raise @moonuuid.Malformed(at=start + i, reason="invalid TypeID digit")
    }
    if i == 0 && v > 7 {
      raise @moonuuid.Malformed(at=start, reason="TypeID suffix overflow")
    }
    hi = (hi << 5) | (lo >> 59)
    lo = (lo << 5) | v.to_uint64()
  }
  { prefix, uuid: Uuid::of_parts(hi, lo), }
}

///|
/// Parse a TypeID v0.3 string.
pub fn TypeId::parse(text : StringView) -> TypeId raise Refused {
  parse(text)
}

///|
/// Entity type prefix (or `""` if untyped).
pub fn TypeId::prefix(self : TypeId) -> String {
  self.prefix
}

///|
/// Underlying 128-bit UUID.
pub fn TypeId::uuid(self : TypeId) -> Uuid {
  self.uuid
}

///|
/// 26-character lowercase TypeID Base32 suffix.
pub fn TypeId::suffix(self : TypeId) -> String {
  format_id("", self.uuid)
}

///|
/// Write the canonical TypeID text directly into a mutable byte slice.
pub fn TypeId::encode_into(
  self : TypeId,
  dst : MutByteSlice,
) -> Int32 raise Refused {
  encode_into_buf(self.prefix, self.uuid, dst)
}

///|
pub impl Show for TypeId with fn output(self, logger) {
  logger.write_string(format_id(self.prefix, self.uuid))
}

///|
pub extend TypeId with Show::{output, to_string}

///|
pub impl ToJson for TypeId with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub impl @json.FromJson for TypeId with fn from_json(json, path) {
  guard json is String(text) else {
    raise @json.JsonDecodeError((path, "a TypeId is written as text"))
  }
  parse(text) catch {
    e => raise @json.JsonDecodeError((path, e.to_string()))
  }
}

///|
pub impl SortableId for TypeId with fn as_bytes(self) {
  self.uuid.bytes()
}

///|
pub impl SortableId for TypeId with fn timestamp_ms(self) {
  SortableId::timestamp_ms(self.uuid)
}

///|
pub impl SortableId for TypeId with fn encode_text(self) {
  self.to_string()
}

///|
pub impl SortableId for TypeId with fn encode_into(self, dst) {
  TypeId::encode_into(self, dst)
}

///|
/// Zero-overhead compile-time phantom-typed TypeID bound to `Tag : IdPrefix`.
#warnings("-unused_type_variable")
struct Id[Tag] {
  uuid : Uuid
}

///|
/// Wrap an existing `Uuid` as `Id[Tag]`, validating `Tag::prefix()`.
pub fn[Tag : IdPrefix] Id::of_uuid(u : Uuid) -> Id[Tag] raise Refused {
  validate_prefix(Tag::prefix())
  { uuid: u, }
}

///|
/// Generate a fresh UUIDv7 `Id[Tag]` from `gen`.
pub fn[Tag : IdPrefix] Id::new(gen : Generator) -> Id[Tag] raise Refused {
  Id::of_uuid(gen.v7())
}

///|
/// Refine a dynamic `TypeId` into `Id[Tag]`, verifying its prefix matches.
pub fn[Tag : IdPrefix] Id::of_typeid(tid : TypeId) -> Id[Tag] raise Refused {
  let want = Tag::prefix()
  validate_prefix(want)
  if tid.prefix != want {
    raise @moonuuid.Malformed(
      at=0,
      reason="expected '\{want}', got '\{tid.prefix}'",
    )
  }
  { uuid: tid.uuid, }
}

///|
/// Parse text as `Id[Tag]`, rejecting any prefix other than `Tag::prefix()`.
pub fn[Tag : IdPrefix] Id::parse(text : StringView) -> Id[Tag] raise Refused {
  Id::of_typeid(parse(text))
}

///|
/// Static entity prefix of `Tag`.
pub fn[Tag : IdPrefix] Id::prefix(self : Id[Tag]) -> String {
  ignore(self)
  Tag::prefix()
}

///|
/// Underlying 128-bit UUID.
pub fn[Tag] Id::uuid(self : Id[Tag]) -> Uuid {
  self.uuid
}

///|
/// 26-character lowercase Base32 suffix.
pub fn[Tag] Id::suffix(self : Id[Tag]) -> String {
  format_id("", self.uuid)
}

///|
/// Erase the phantom tag into a dynamic `TypeId`.
pub fn[Tag : IdPrefix] Id::to_typeid(self : Id[Tag]) -> TypeId raise Refused {
  TypeId::of_uuid(Tag::prefix(), self.uuid)
}

///|
/// Canonical prefixed TypeID string.
pub fn[Tag : IdPrefix] Id::to_string(self : Id[Tag]) -> String {
  format_id(Tag::prefix(), self.uuid)
}

///|
/// Write the canonical prefixed TypeID directly into a mutable byte slice.
pub fn[Tag : IdPrefix] Id::encode_into(
  self : Id[Tag],
  dst : MutByteSlice,
) -> Int32 raise Refused {
  encode_into_buf(Tag::prefix(), self.uuid, dst)
}

///|
pub impl[Tag] Eq for Id[Tag] with fn equal(self, other) {
  self.uuid == other.uuid
}

///|
pub impl[Tag] Compare for Id[Tag] with fn compare(self, other) {
  self.uuid.compare(other.uuid)
}

///|
pub impl[Tag] Hash for Id[Tag] with fn hash_combine(self, hasher) {
  self.uuid.hash_combine(hasher)
}

///|
pub impl[Tag] @debug.Debug for Id[Tag] with fn to_repr(self) {
  self.uuid.to_repr()
}

///|
pub impl[Tag : IdPrefix] Show for Id[Tag] with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
pub impl[Tag : IdPrefix] ToJson for Id[Tag] with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub impl[Tag : IdPrefix] @json.FromJson for Id[Tag] with fn from_json(
  json,
  path,
) {
  guard json is String(text) else {
    raise @json.JsonDecodeError((path, "a TypeID is written as text"))
  }
  Id::parse(text) catch {
    e => raise @json.JsonDecodeError((path, e.to_string()))
  }
}

///|
pub impl[Tag : IdPrefix] SortableId for Id[Tag] with fn as_bytes(self) {
  self.uuid.bytes()
}

///|
pub impl[Tag : IdPrefix] SortableId for Id[Tag] with fn timestamp_ms(self) {
  SortableId::timestamp_ms(self.uuid)
}

///|
pub impl[Tag : IdPrefix] SortableId for Id[Tag] with fn encode_text(self) {
  self.to_string()
}

///|
pub impl[Tag : IdPrefix] SortableId for Id[Tag] with fn encode_into(self, dst) {
  Id::encode_into(self, dst)
}
