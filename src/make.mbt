///|
/// 100-nanosecond intervals between 1582-10-15, where version 1 and 6
/// timestamps start, and 1970-01-01.
pub let gregorian_offset : Int64 = 0x01b21dd213814000L

///|
/// A version 1 or 6 timestamp from nanoseconds since 1970.
pub fn ticks_of(unix_nanos : Int64) -> Int64 {
  unix_nanos / 100L + gregorian_offset
}

///|
/// Version and variant written over the bits they occupy.
fn stamp(hi : UInt64, lo : UInt64, version : Int32) -> Uuid {
  Uuid::of_parts(
    (hi & 0xFFFFFFFFFFFF0FFFUL) | (version.to_uint64() << 12),
    (lo & 0x3FFFFFFFFFFFFFFFUL) | 0x8000000000000000UL,
  )
}

///|
/// Time-based: a 60-bit timestamp from `ticks_of`, a 14-bit clock sequence
/// and a 48-bit node, laid out with the low time bits first.
pub fn v1(ticks~ : Int64, clock_seq~ : Int32, node~ : Int64) -> Uuid {
  let t = ticks.reinterpret_as_uint64()
  let hi = ((t & 0xFFFFFFFFUL) << 32) |
    (((t >> 32) & 0xFFFFUL) << 16) |
    ((t >> 48) & 0x0FFFUL)
  let lo = ((clock_seq.to_uint64() & 0x3FFFUL) << 48) |
    (node.reinterpret_as_uint64() & 0xFFFFFFFFFFFFUL)
  stamp(hi, lo, 1)
}

///|
/// Version 1's fields with the timestamp's high bits first, so the
/// identifiers sort in time order.
pub fn v6(ticks~ : Int64, clock_seq~ : Int32, node~ : Int64) -> Uuid {
  let t = ticks.reinterpret_as_uint64()
  let hi = (((t >> 12) & 0xFFFFFFFFFFFFUL) << 16) | (t & 0x0FFFUL)
  let lo = ((clock_seq.to_uint64() & 0x3FFFUL) << 48) |
    (node.reinterpret_as_uint64() & 0xFFFFFFFFFFFFUL)
  stamp(hi, lo, 6)
}

///|
fn of_digest(digest : Bytes, version : Int32) -> Uuid {
  let (hi, lo) = of16(digest[0:16]).parts()
  stamp(hi, lo, version)
}

///|
/// Name-based with MD5: the same namespace and name always give the same
/// identifier. The name is hashed as UTF-8.
pub fn v3(space : Uuid, name : StringView) -> Uuid {
  let h = @md5.Hasher::new()
  h.write(space.bytes())
  h.write(@utf8.encode(name))
  of_digest(h.finish(), 3)
}

///|
/// Name-based with SHA-1, preferred over version 3.
pub fn v5(space : Uuid, name : StringView) -> Uuid {
  let h = @sha1.Hasher::new()
  h.write(space.bytes())
  h.write(@utf8.encode(name))
  of_digest(h.finish(), 5)
}

///|
/// Random: 122 of the 16 bytes given are kept.
pub fn v4(random : BytesView) -> Uuid raise Refused {
  let id = Uuid::of_bytes(random)
  let (hi, lo) = id.parts()
  stamp(hi, lo, 4)
}

///|
/// Milliseconds since 1970 in the top 48 bits, then 74 bits from the 10
/// random bytes given: a 42-bit counter whose top bit starts clear, so a
/// generator can count up within a millisecond, and 32 random bits.
pub fn v7(millis~ : Int64, random : BytesView) -> Uuid raise Refused {
  if random.length() != 10 {
    raise Size(want=10, got=random.length())
  }
  let (counter, tail) = counter_and_tail(random)
  seven(millis.reinterpret_as_uint64(), counter, tail)
}

///|
/// The first six bytes as the counter, top bit clear; the last four as the
/// tail.
fn counter_and_tail(random : BytesView) -> (UInt64, UInt64) {
  let mut head = 0UL
  for i in 0..<6 {
    head = (head << 8) | random[i].to_uint64()
  }
  let mut tail = 0UL
  for i in 6..<10 {
    tail = (tail << 8) | random[i].to_uint64()
  }
  (head & 0x1FFFFFFFFFFUL, tail)
}

///|
/// Version 7 from its three parts: milliseconds, the 42-bit counter split
/// across the version and variant bits, and the 32-bit tail.
fn seven(millis : UInt64, counter : UInt64, tail : UInt64) -> Uuid {
  let hi = ((millis & 0xFFFFFFFFFFFFUL) << 16) | ((counter >> 30) & 0x0FFFUL)
  let lo = ((counter & 0x3FFFFFFFUL) << 32) | (tail & 0xFFFFFFFFUL)
  stamp(hi, lo, 7)
}

///|
/// Custom: 122 bits of the 16 bytes given, laid out as the caller likes;
/// only version and variant are written over.
pub fn v8(custom : BytesView) -> Uuid raise Refused {
  let id = Uuid::of_bytes(custom)
  let (hi, lo) = id.parts()
  stamp(hi, lo, 8)
}

///|
/// Name-based UUIDv8 with SHA-256 (RFC 9562 Appendix B.2): hashes the 16-byte
/// namespace followed by `name`, keeping the first 128 bits with version 8 and
/// RFC 9562 variant bits stamped.
pub fn v8_sha256(space : Uuid, name : BytesView) -> Uuid {
  let h = @sha2.Hasher::new(kind=Sha256)
  h.write(space.bytes())
  h.write(name)
  of_digest(h.finish(), 8)
}

///|
/// Time-ordered sharded UUIDv8: places 48-bit Unix milliseconds in the top
/// bits, `shard` in the leading `shard_bits` (`1..=62`) of the 74-bit payload
/// across `custom_b` and `custom_c`, and fills the remaining `74 - shard_bits`
/// low bits from `rand`.
pub fn v8_sharded(
  millis~ : Int64,
  shard~ : UInt64,
  shard_bits~ : Int32,
  rand~ : BytesView,
) -> Uuid raise Refused {
  if millis < 0L || millis > 0xFFFFFFFFFFFFL {
    raise Exceeded(reason="v8_sharded millis out of 48-bit range")
  }
  if shard_bits < 1 || shard_bits > 62 {
    raise Malformed(at=0, reason="shard_bits must be between 1 and 62")
  }
  if shard >> shard_bits != 0UL {
    raise Exceeded(reason="shard exceeds \{shard_bits}-bit range")
  }
  let rem_bits = 74 - shard_bits
  let need = (rem_bits + 7) / 8
  if rand.length() < need {
    raise Size(want=need, got=rand.length())
  }
  let mut r_hi = 0UL
  let mut r_lo = 0UL
  for i in 0..<need {
    let b = rand[i].to_uint64()
    r_hi = ((r_hi << 8) | (r_lo >> 54)) & 0xFFFUL
    r_lo = ((r_lo << 8) | b) & 0x3FFFFFFFFFFFFFFFUL
  }
  let (custom_b, custom_c) = if shard_bits <= 12 {
    let shift = 12 - shard_bits
    let b_mask = (1UL << shift) - 1UL
    ((shard << shift) | (r_hi & b_mask), r_lo)
  } else {
    let low_bits = shard_bits - 12
    let c_rand_bits = 62 - low_bits
    let low_mask = (1UL << low_bits) - 1UL
    let c_rand_mask = (1UL << c_rand_bits) - 1UL
    (
      shard >> low_bits,
      ((shard & low_mask) << c_rand_bits) | (r_lo & c_rand_mask),
    )
  }
  let hi = ((millis.reinterpret_as_uint64() & 0xFFFFFFFFFFFFUL) << 16) |
    (custom_b & 0xFFFUL)
  let lo = custom_c & 0x3FFFFFFFFFFFFFFFUL
  stamp(hi, lo, 8)
}

///|
/// Extract the 48-bit Unix millisecond timestamp from a `v8_sharded` UUID.
pub fn Uuid::v8_millis(self : Uuid) -> Int64 {
  (self.hi >> 16).reinterpret_as_int64()
}

///|
/// Extract the `shard_bits`-wide (`1..=62`) shard key from a `v8_sharded` UUID.
pub fn Uuid::v8_shard(self : Uuid, shard_bits~ : Int32) -> UInt64 raise Refused {
  if shard_bits < 1 || shard_bits > 62 {
    raise Malformed(at=0, reason="shard_bits must be between 1 and 62")
  }
  let custom_b = self.hi & 0xFFFUL
  let custom_c = self.lo & 0x3FFFFFFFFFFFFFFFUL
  if shard_bits <= 12 {
    custom_b >> (12 - shard_bits)
  } else {
    let low_bits = shard_bits - 12
    (custom_b << low_bits) | (custom_c >> (62 - low_bits))
  }
}
