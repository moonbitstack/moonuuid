// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "FlakeLayout presets and custom validation" {
  assert_eq(
    @flake.snowflake.time_bits() +
    @flake.snowflake.node_bits() +
    @flake.snowflake.seq_bits(),
    63,
  )
  assert_eq(
    @flake.sonyflake.time_bits() +
    @flake.sonyflake.node_bits() +
    @flake.sonyflake.seq_bits(),
    63,
  )
  assert_eq(@flake.tsid.time_bits(), 42)
  assert_eq(@flake.tsid.node_bits(), 10)
  assert_eq(@flake.tsid.seq_bits(), 12)
  let custom = @flake.FlakeLayout::custom(
    epoch_ms=1_700_000_000_000L,
    time_bits=40,
    node_bits=11,
    seq_bits=12,
  )
  assert_eq(custom.max_node(), 2047L)
  assert_eq(custom.max_seq(), 4095L)
  // Invalid sum != 63 rejected
  let bad_sum : Result[@flake.FlakeLayout, Error] = Ok(
    @flake.FlakeLayout::custom(
      epoch_ms=0L,
      time_bits=40,
      node_bits=10,
      seq_bits=12,
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_sum is Err(_))
  // Non-positive unit_ms rejected
  let bad_unit : Result[@flake.FlakeLayout, Error] = Ok(
    @flake.FlakeLayout::custom(
      epoch_ms=0L,
      unit_ms=0L,
      time_bits=41,
      node_bits=10,
      seq_bits=12,
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_unit is Err(_))
}

///|
test "Flake presets generate strictly increasing positive Int64 and TSID round-trip" {
  let base_ns = 1_761_350_400_000_000_000L
  for layout in [@flake.snowflake, @flake.sonyflake, @flake.tsid] {
    let now = Ref(base_ns)
    let gen = @flake.FlakeGenerator::new(clock=() => now.val, node=42L, layout~)
    let mut prev = gen.next()
    assert_true(prev.to_int64() > 0L)
    assert_eq(prev.node(), 42L)
    assert_eq(prev.sequence(), 0L)
    for i in 1..<20 {
      if i % 5 == 0 {
        now.val = now.val + 10_000_000L
      }
      let cur = gen.next()
      assert_true(cur.to_int64() > 0L)
      assert_true(prev < cur)
      assert_true(prev.to_tsid_string() < cur.to_tsid_string())
      assert_eq(cur.node(), 42L)
      assert_eq(
        @flake.Flake::of_tsid_string(cur.to_tsid_string(), layout~),
        cur,
      )
      assert_eq(@flake.Flake::of_base62(cur.to_base62(), layout~), cur)
      assert_eq(@flake.Flake::of_bytes(cur.bytes(), layout~), cur)
      prev = cur
    }
  }
  assert_eq(@flake.Flake::of_int64(0L).to_tsid_string(), "0000000000000")
  assert_eq(
    @flake.Flake::of_int64(0x7FFFFFFFFFFFFFFFL).to_tsid_string(),
    "7ZZZZZZZZZZZZ",
  )
  let neg : Result[@flake.Flake, Error] = Ok(@flake.Flake::of_int64(-1L)) catch {
    e => Err(e)
  }
  assert_true(neg is Err(_))
  let over : Result[@flake.Flake, Error] = Ok(
    @flake.Flake::of_tsid_string("8000000000000"),
  ) catch {
    e => Err(e)
  }
  assert_true(over is Err(_))
}

///|
test "FlakeGenerator honors DriftPolicy and strict sequence overflow" {
  let tiny = @flake.FlakeLayout::custom(
    epoch_ms=1_700_000_000_000L,
    time_bits=50,
    node_bits=11,
    seq_bits=2,
  ) // max_seq = 3
  let now = Ref(1_700_000_100_000_000_000L)
  let cfg_strict = @moonuuid.GenConfig::resolve(
    drift=@moonuuid.Refuse(1_000_000L),
    strict_overflow=true,
  )
  let gen = @flake.FlakeGenerator::new(
    clock=() => now.val,
    node=7L,
    layout=tiny,
    config=cfg_strict,
  )
  for s in 0L..<4L {
    let f = gen.next()
    assert_eq(f.sequence(), s)
  }
  // 5th call in same tick overflows 2-bit sequence
  let ovf = try {
    ignore(gen.next())
    None
  } catch {
    e => Some(e.error_class())
  }
  assert_eq(ovf, Some(@moonuuid.Exceeded))
  // Large rollback refused
  now.val = 1_700_000_000_000_000_000L
  let drift = try {
    ignore(gen.next())
    None
  } catch {
    e => Some(e.error_class())
  }
  assert_eq(drift, Some(@moonuuid.Exceeded))
}
