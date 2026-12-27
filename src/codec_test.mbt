// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "RFC 9562 Appendix B.2 v8_sha256 exact vector" {
  let id = @moonuuid.v8_sha256(@moonuuid.namespace_dns, b"www.example.com")
  assert_eq(id.to_string(), "5c146b14-3c52-8afd-938a-375d0df1fbf6")
  assert_eq(id.version(), Some(8))
  assert_eq(id.variant(), @moonuuid.Rfc)
}

///|
test "v8_sharded timestamp and shard round-trip without crosstalk" {
  let rand = b"\xDE\xAD\xBE\xEF\x01\x23\x45\x67\x89\xAB"
  let cases : Array[(Int32, UInt64)] = [
    (1, 1UL),
    (8, 0xA5UL),
    (12, 0xF0DUL),
    (13, 0x1A2BUL),
    (16, 0xBEEFUL),
    (32, 0xCAFEBABEUL),
    (62, 0x3A5A5A5A5A5A5A5AUL),
  ]
  for pair in cases {
    let (bits, shard) = pair
    let ms = 1_761_350_400_123L
    let id = @moonuuid.v8_sharded(millis=ms, shard~, shard_bits=bits, rand~)
    assert_eq(id.version(), Some(8))
    assert_eq(id.variant(), @moonuuid.Rfc)
    assert_eq(id.v8_millis(), ms)
    assert_eq(id.v8_shard(shard_bits=bits), shard)
  }
  let bad_bits : Result[@moonuuid.Uuid, Error] = Ok(
    @moonuuid.v8_sharded(millis=1L, shard=0UL, shard_bits=0, rand~),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_bits is Err(_))
  let overflow_shard : Result[@moonuuid.Uuid, Error] = Ok(
    @moonuuid.v8_sharded(millis=1L, shard=16UL, shard_bits=4, rand~),
  ) catch {
    e => Err(e)
  }
  assert_true(overflow_shard is Err(_))
}

///|
test "GenConfig merges Preset < Config < Flat via moonknob" {
  let base = @moonuuid.GenConfig::resolve(
    drift=@moonuuid.BorrowCounter,
    subsec=@moonuuid.Frac12,
  )
  assert_eq(base.drift, @moonuuid.BorrowCounter)
  assert_eq(base.subsec, @moonuuid.Frac12)
  assert_false(base.strict_overflow)
  let flat = @moonuuid.GenConfig::resolve(
    config=base,
    drift=@moonuuid.Refuse(5_000_000L),
    strict_overflow=true,
  )
  assert_eq(flat.drift, @moonuuid.Refuse(5_000_000L))
  assert_eq(flat.subsec, @moonuuid.Frac12)
  assert_true(flat.strict_overflow)
  let base_wins = @moonuuid.GenConfig::resolve(
    config=base,
    drift=@moonuuid.StepForward,
    wins=@moonknob.Base,
  )
  assert_eq(base_wins.drift, @moonuuid.BorrowCounter)
}

///|
test "v7 DriftPolicy StepForward, BorrowCounter, Refuse, and Frac12" {
  let rng = @moonuuid.source_of(
    @moonrand.seeded(b"moonuuid-drift-seed-000000000001"),
  )
  let now = Ref(10_000_000_000L)
  // StepForward on 50ms backward jump
  let gen_step = @moonuuid.Generator::new(
    clock=() => now.val,
    random=rng,
    drift=@moonuuid.StepForward,
  )
  let a = gen_step.v7()
  now.val = 9_950_000_000L
  let b = gen_step.v7()
  assert_true(a < b)
  assert_eq(b.time(), a.time() + 1L)
  // BorrowCounter stays on previous ms while incrementing counter
  now.val = 20_000_000_000L
  let gen_borrow = @moonuuid.Generator::new(
    clock=() => now.val,
    random=rng,
    drift=@moonuuid.BorrowCounter,
  )
  let c = gen_borrow.v7()
  now.val = 19_950_000_000L
  let d = gen_borrow.v7()
  assert_true(c < d)
  assert_eq(d.time(), c.time())
  // Refuse tolerates <= 5ms, rejects 50ms backward jump with Exceeded
  now.val = 30_000_000_000L
  let gen_refuse = @moonuuid.Generator::new(
    clock=() => now.val,
    random=rng,
    drift=@moonuuid.Refuse(5_000_000L),
  )
  let e1 = gen_refuse.v7()
  now.val = 29_996_000_000L // 4ms backward: tolerated
  let e2 = gen_refuse.v7()
  assert_true(e1 < e2)
  now.val = 29_950_000_000L // 50ms backward: refused
  let rejected = try {
    ignore(gen_refuse.v7())
    None
  } catch {
    err => Some(err.error_class())
  }
  assert_eq(rejected, Some(@moonuuid.Exceeded))
  // RFC 9562 §6.2 Method 3 Frac12 encodes 12-bit sub-ms fraction cleanly
  let t = Ref(50_000_500_000L) // +0.5ms -> frac12 = 2048 = 0x800
  let gen_frac = @moonuuid.Generator::new(
    clock=() => t.val,
    random=rng,
    subsec=@moonuuid.Frac12,
    drift=@moonuuid.BorrowCounter,
  )
  let f1 = gen_frac.v7()
  let (hi1, _) = f1.parts()
  assert_eq(hi1 & 0xFFFUL, 0x800UL)
  let f2 = gen_frac.v7() // same ns -> monotonic increment
  assert_true(f1 < f2)
  t.val = 50_000_750_000L // +0.75ms -> frac12 = 3072 = 0xC00
  let f3 = gen_frac.v7()
  let (hi3, _) = f3.parts()
  assert_eq(hi3 & 0xFFFUL, 0xC00UL)
  assert_true(f2 < f3)
  t.val = 49_950_000_000L // 50ms rollback under BorrowCounter
  let f4 = gen_frac.v7()
  assert_true(f3 < f4)
}

///|
test "v7_batch 100,000 same-ms IDs stay strictly monotonic" {
  let rng = @moonuuid.source_of(
    @moonrand.seeded(b"moonuuid-batch-seed-000000000002"),
  )
  let gen = @moonuuid.Generator::new(
    clock=() => 1_761_350_400_000_000_000L,
    random=rng,
  )
  let batch = gen.v7_batch(100_000)
  assert_eq(batch.length(), 100_000)
  for i in 1..<batch.length() {
    assert_true(batch[i - 1] < batch[i])
  }
}

///|
test "encode_into, parse_utf8, base64url, and base58 round-trip" {
  let id = @moonuuid.parse("017f22e2-79b0-7cc3-98c4-dc0c0c07398f")
  let buf = @slice.MutByteSlice::alloc(64)
  let n_hyph = id.encode_into(buf)
  assert_eq(n_hyph, 36)
  assert_eq(@moonuuid.parse_utf8(buf.to_bytes()[0:36]), id)
  let n_simple = id.encode_into(buf, format=@moonuuid.Simple)
  assert_eq(n_simple, 32)
  assert_eq(@moonuuid.parse_utf8(buf.to_bytes()[0:32]), id)
  let n_urn = id.encode_into(buf, format=@moonuuid.Urn)
  assert_eq(n_urn, 45)
  assert_eq(@moonuuid.parse_utf8(buf.to_bytes()[0:45]), id)
  let n_braced = id.encode_into(buf, format=@moonuuid.Braced)
  assert_eq(n_braced, 38)
  assert_eq(@moonuuid.parse_utf8(buf.to_bytes()[0:38]), id)
  let b64 = id.to_base64url()
  assert_eq(b64.length(), 22)
  assert_eq(@moonuuid.Uuid::of_base64url(b64), id)
  let n_b64 = id.encode_into(buf, format=@moonuuid.Base64Url)
  assert_eq(n_b64, 22)
  let b58 = id.to_base58()
  assert_eq(@moonuuid.Uuid::of_base58(b58), id)
  assert_eq(@moonuuid.Uuid::of_base58(@moonuuid.nil.to_base58()), @moonuuid.nil)
  assert_eq(@moonuuid.Uuid::of_base58(@moonuuid.max.to_base58()), @moonuuid.max)
  let n_b58 = id.encode_into(buf, format=@moonuuid.Base58)
  assert_eq(n_b58, b58.length())
  // Short buffer refuses with Size
  let tiny = @slice.MutByteSlice::alloc(10)
  let too_small : Result[Int32, Error] = Ok(id.encode_into(tiny)) catch {
    e => Err(e)
  }
  assert_true(too_small is Err(_))
  // parse_utf8 refuses >32 hex digits and invalid bytes with exact offset
  let too_long = try {
    ignore(@moonuuid.parse_utf8(b"c232ab00-9414-11ec-b3c8-9f6bdeced8466"))
    "parsed"
  } catch {
    e => e.to_string()
  }
  assert_eq(too_long, "more than 32 hexadecimal digits at 36")
  let bad_utf8 = try {
    ignore(@moonuuid.parse_utf8(b"c232ab00-9414-11ec-b3c8-9f6bdeced84g"))
    "parsed"
  } catch {
    e => e.to_string()
  }
  assert_eq(bad_utf8, "\"g\" is not a hexadecimal digit at 35")
  // Deterministic RandSource bridge reproduces identical sequences
  let r1 = @moonuuid.source_of(
    @moonrand.seeded(b"deterministic-bridge-seed-000001"),
  )
  let r2 = @moonuuid.source_of(
    @moonrand.seeded(b"deterministic-bridge-seed-000001"),
  )
  let g1 = @moonuuid.Generator::new(clock=() => 42_000_000L, random=r1)
  let g2 = @moonuuid.Generator::new(clock=() => 42_000_000L, random=r2)
  assert_eq(g1.v7(), g2.v7())
  assert_eq(g1.v4(), g2.v4())
}
