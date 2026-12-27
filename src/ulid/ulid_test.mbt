// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "ULID spec boundary vectors and Crockford aliasing" {
  assert_eq(@ulid.nil.to_string(), "00000000000000000000000000")
  assert_eq(@ulid.max.to_string(), "7ZZZZZZZZZZZZZZZZZZZZZZZZZ")
  assert_true(@ulid.nil.is_nil())
  assert_true(@ulid.max.is_max())
  assert_eq(@ulid.parse("00000000000000000000000000"), @ulid.nil)
  assert_eq(@ulid.parse("7zzzzzzzzzzzzzzzzzzzzzzzzz"), @ulid.max)
  assert_eq(
    @ulid.parse("OoIiLl00000000000000000000"),
    @ulid.parse("00111100000000000000000000"),
  )
  let spec = @ulid.parse("01ARZ3NDEKTSV4RRFFQ69G5FAV")
  assert_eq(spec.timestamp_ms(), 1469922850259L)
  assert_eq(spec.to_string(), "01ARZ3NDEKTSV4RRFFQ69G5FAV")
  let spec_ts = @ulid.Ulid::make(
    millis=1469918176385L,
    Bytes::make(10, b'\x00'),
  )
  assert_eq(spec_ts.to_string(), "01ARYZ6S410000000000000000")
  // First char > '7' must be rejected (128-bit overflow)
  let over : Result[@ulid.Ulid, Error] = Ok(
    @ulid.parse("80000000000000000000000000"),
  ) catch {
    e => Err(e)
  }
  assert_true(over is Err(_))
  // Invalid Crockford letter 'U' rejected
  let bad_u : Result[@ulid.Ulid, Error] = Ok(
    @ulid.parse("01ARZ3NDEKTSV4RRFFQ69G5FAU"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_u is Err(_))
  // Wrong length rejected
  let short : Result[@ulid.Ulid, Error] = Ok(@ulid.parse("01ARZ3NDEK")) catch {
    e => Err(e)
  }
  assert_true(short is Err(_))
}

///|
test "ULID <-> UUID order-preserving O(1) bijection and encode_into" {
  let a = @ulid.Ulid::make(millis=1_000L, Bytes::make(10, b'\x01'))
  let b = @ulid.Ulid::make(millis=1_000L, Bytes::make(10, b'\x02'))
  let c = @ulid.Ulid::make(millis=1_001L, Bytes::make(10, b'\x00'))
  assert_true(a < b && b < c)
  assert_true(a.to_uuid() < b.to_uuid() && b.to_uuid() < c.to_uuid())
  assert_true(a.to_string() < b.to_string() && b.to_string() < c.to_string())
  assert_eq(@ulid.Ulid::of_uuid(a.to_uuid()), a)
  assert_eq(@ulid.Ulid::of_bytes(c.bytes()), c)
  let buf = @slice.MutByteSlice::alloc(26)
  assert_eq(a.encode_into(buf), 26)
  let encoded = buf.to_bytes()
  let expected = a.to_string()
  for i in 0..<26 {
    assert_eq(encoded[i].to_int(), expected[i].to_int())
  }
  let j = Json(a)
  let back : @ulid.Ulid = @json.from_json(j)
  assert_eq(back, a)
}

///|
test "UlidGenerator monotonic 80-bit increment and overflow Exceeded" {
  let now = Ref(5_000_000_000L)
  let gen = @ulid.UlidGenerator::new(
    clock=() => now.val,
    random=@moonseed.Replay::new(Bytes::make(30, b'\x12')),
  )
  let u1 = gen.next()
  let u2 = gen.next()
  let u3 = gen.next()
  assert_eq(u1.timestamp_ms(), 5_000L)
  assert_eq(u2.timestamp_ms(), 5_000L)
  assert_true(u1 < u2 && u2 < u3)
  assert_true(
    u1.to_string() < u2.to_string() && u2.to_string() < u3.to_string(),
  )
  // Overflow when all 80 random bits are 1
  let gen_max = @ulid.UlidGenerator::new(
    clock=() => 7_000_000_000L,
    random=@moonseed.Replay::new(Bytes::make(20, b'\xFF')),
  )
  ignore(gen_max.next())
  let cls = try {
    ignore(gen_max.next())
    None
  } catch {
    e => Some(e.error_class())
  }
  assert_eq(cls, Some(@moonuuid.Exceeded))
  // Refuse policy on excessive clock rollback
  let t = Ref(10_000_000_000L)
  let cfg = @moonuuid.GenConfig::resolve(drift=@moonuuid.Refuse(1_000_000L))
  let gen_ref = @ulid.UlidGenerator::new(
    clock=() => t.val,
    random=@moonseed.Replay::new(Bytes::make(20, b'\x01')),
    config=cfg,
  )
  ignore(gen_ref.next())
  t.val = 9_990_000_000L
  let drift_err = try {
    ignore(gen_ref.next())
    None
  } catch {
    e => Some(e.error_class())
  }
  assert_eq(drift_err, Some(@moonuuid.Exceeded))
}
