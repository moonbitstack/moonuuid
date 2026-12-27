// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "NanoID presets, mask_for, collision_days, and recommended_length" {
  assert_eq(@nanoid.mask_for(2), 1)
  assert_eq(@nanoid.mask_for(3), 3)
  assert_eq(@nanoid.mask_for(32), 31)
  assert_eq(@nanoid.mask_for(36), 63)
  assert_eq(@nanoid.mask_for(62), 63)
  assert_eq(@nanoid.mask_for(64), 63)
  assert_eq(@nanoid.mask_for(256), 255)
  let rng = @moonuuid.source_of(
    @moonrand.seeded(b"moonuuid-nanoid-seed-00000000001"),
  )
  let s1 = @nanoid.nanoid(random=rng)
  assert_eq(s1.length(), 21)
  let s2 = @nanoid.nanoid(size=12, alphabet=@nanoid.NoLookalikes, random=rng)
  assert_eq(s2.length(), 12)
  let s3 = @nanoid.nanoid(size=16, alphabet=@nanoid.Crockford, random=rng)
  assert_eq(s3.length(), 16)
  let s4 = @nanoid.nanoid(size=8, alphabet=@nanoid.Custom("ab"), random=rng)
  assert_eq(s4.length(), 8)
  for c in s4.iter() {
    assert_true(c == 'a' || c == 'b')
  }
  let days = @nanoid.collision_days(size=21, alphabet_size=64, per_hour=1000.0)
  assert_true(days > 1_000_000_000.0)
  let rec = @nanoid.recommended_length(
    alphabet_size=64,
    per_hour=1000.0,
    days=365.0,
    probability=0.01,
  )
  assert_true(
    @nanoid.collision_days(
      size=rec,
      alphabet_size=64,
      per_hour=1000.0,
      probability=0.01,
    ) >=
    365.0,
  )
  assert_true(
    @nanoid.collision_days(
      size=rec - 1,
      alphabet_size=64,
      per_hour=1000.0,
      probability=0.01,
    ) <
    365.0,
  )
}

///|
test "NanoID chi-squared uniformity on non-power-of-2 alphabets (62 and 36)" {
  let rng = @moonuuid.source_of(
    @moonrand.seeded(b"moonuuid-chi2-uniform-seed-00001"),
  )
  // Test 62-char Alphanumeric (62,000 samples => expected 1000/bucket; df=61, p<0.001 crit ~ 100.9)
  let alpha62 = @nanoid.Alphanumeric.chars().iter().collect()
  let counts62 = FixedArray::make(62, 0)
  let id62 = @nanoid.nanoid(
    size=62_000,
    alphabet=@nanoid.Alphanumeric,
    random=rng,
  )
  for c in id62.iter() {
    let mut idx = -1
    for j in 0..<62 {
      if alpha62[j] == c {
        idx = j
        break
      }
    }
    assert_true(idx >= 0)
    counts62[idx] += 1
  }
  let mut chi2_62 = 0.0
  for i in 0..<62 {
    let diff = counts62[i].to_double() - 1000.0
    chi2_62 += diff * diff / 1000.0
  }
  assert_true(chi2_62 < 110.0)
  // Test 36-char lowercase alphanumeric (36,000 samples => expected 1000/bucket; df=35, p<0.001 crit ~ 66.6)
  let alpha36 = "0123456789abcdefghijklmnopqrstuvwxyz"
  let glyphs36 = alpha36.iter().collect()
  let counts36 = FixedArray::make(36, 0)
  let id36 = @nanoid.nanoid(
    size=36_000,
    alphabet=@nanoid.Custom(alpha36),
    random=rng,
  )
  for c in id36.iter() {
    let mut idx = -1
    for j in 0..<36 {
      if glyphs36[j] == c {
        idx = j
        break
      }
    }
    assert_true(idx >= 0)
    counts36[idx] += 1
  }
  let mut chi2_36 = 0.0
  for i in 0..<36 {
    let diff = counts36[i].to_double() - 1000.0
    chi2_36 += diff * diff / 1000.0
  }
  assert_true(chi2_36 < 75.0)
}

///|
test "Cuid2Generator starts with [a-z], is deterministic with explicit inputs, and validates" {
  let r1 = @moonuuid.source_of(
    @moonrand.seeded(b"moonuuid-cuid2-seed-000000000001"),
  )
  let r2 = @moonuuid.source_of(
    @moonrand.seeded(b"moonuuid-cuid2-seed-000000000001"),
  )
  let g1 = @nanoid.Cuid2Generator::new(
    clock=() => 1_761_350_400_000_000_000L,
    random=r1,
    fingerprint="worker-01",
    length=24,
    start_counter=100L,
  )
  let g2 = @nanoid.Cuid2Generator::new(
    clock=() => 1_761_350_400_000_000_000L,
    random=r2,
    fingerprint="worker-01",
    length=24,
    start_counter=100L,
  )
  let seen : Map[String, Bool] = Map([])
  for _ in 0..<50 {
    let a = g1.next()
    let b = g2.next()
    assert_eq(a, b)
    assert_eq(a.length(), 24)
    assert_true(@nanoid.is_cuid(a))
    assert_false(seen.contains(a))
    seen[a] = true
  }
  assert_false(@nanoid.is_cuid("1abc"))
  assert_false(@nanoid.is_cuid("Aabc"))
  assert_false(@nanoid.is_cuid("a"))
  assert_false(@nanoid.is_cuid("ab_cd"))
  let bad_len : Result[@nanoid.Cuid2Generator, Error] = Ok(
    @nanoid.Cuid2Generator::new(clock=() => 0L, random=r1, length=1),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_len is Err(_))
}
