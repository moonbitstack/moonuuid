// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
enum AccountTag {}

///|
impl @typeid.IdPrefix for AccountTag with fn prefix() {
  "acct"
}

///|
fn cursor_page(
  items : Array[&@moonuuid.SortableId],
  after_text : String,
) -> Array[String] raise {
  let buf = @slice.MutByteSlice::alloc(128)
  let out : Array[String] = []
  for item in items {
    let text = item.encode_text()
    let n = item.encode_into(buf)
    assert_eq(n, text.length())
    assert_true(item.as_bytes().length() > 0)
    assert_true(item.timestamp_ms() is Some(_))
    if text > after_text {
      out.push(text)
    }
  }
  out
}

///|
test "all seven Z3 law functions hold on boundary inputs" {
  assert_true(@laws.law_version_stamp_roundtrip(0xAB, 4))
  assert_true(@laws.law_version_stamp_roundtrip(0xFF, 7))
  assert_true(@laws.law_variant_rfc_bits(0x3F))
  assert_true(@laws.law_ulid_first_char_no_overflow(0, 0))
  assert_true(@laws.law_ulid_first_char_no_overflow(7, 31))
  assert_true(@laws.law_base32_lex_order_isomorphic(0, 9, 0, 10))
  assert_true(@laws.law_base32_lex_order_isomorphic(31, 0, 10, 31))
  assert_true(@laws.law_flake_layout_non_negative_disjoint(41, 10, 12))
  assert_true(@laws.law_flake_layout_non_negative_disjoint(39, 16, 8))
  assert_true(@laws.law_nanoid_mask_unbiased_bound(62, 63, 61))
  assert_true(@laws.law_nanoid_mask_unbiased_bound(36, 63, 40))
  assert_true(@laws.law_v7_generator_monotonic(100, 5, 100, 1000, 0))
  assert_true(@laws.law_v7_generator_monotonic(100, 1000, 90, 1000, 0))
}

///|
test "generic SortableId cursor traverses all seven identifier families" {
  let now = Ref(1_761_350_400_000_000_000L)
  let replay = @moonseed.Replay::new(
    Bytes::makei(256, i => (i * 29 + 3).to_byte()),
  )
  let gen = @moonuuid.Generator::new(clock=() => now.val, random=replay)
  let u1 = gen.v7()
  let u2 = gen.v7()
  let ulid_gen = @ulid.UlidGenerator::new(clock=() => now.val, random=replay)
  let l1 = ulid_gen.next()
  let l2 = ulid_gen.next()
  let tid1 = @typeid.TypeId::new("inv", gen)
  let tid2 = @typeid.TypeId::new("inv", gen)
  let pid1 : @typeid.Id[AccountTag] = @typeid.Id::new(gen)
  let pid2 : @typeid.Id[AccountTag] = @typeid.Id::new(gen)
  let k1 = @ksuid.Ksuid::make(unix_sec=1_761_350_400L, Bytes::make(16, b'\x01'))
  let k2 = @ksuid.Ksuid::make(unix_sec=1_761_350_401L, Bytes::make(16, b'\x00'))
  let xgen = @ksuid.XidGenerator::new(
    clock=() => now.val,
    machine=1,
    pid=2,
    start_counter=10,
  )
  let x1 = xgen.next()
  let x2 = xgen.next()
  let fgen = @flake.FlakeGenerator::new(clock=() => now.val, node=5L)
  let f1 = fgen.next()
  let f2 = fgen.next()
  assert_eq(cursor_page([u1, u2], u1.to_string()), [u2.to_string()])
  assert_eq(cursor_page([l1, l2], l1.to_string()), [l2.to_string()])
  assert_eq(cursor_page([tid1, tid2], tid1.to_string()), [tid2.to_string()])
  assert_eq(cursor_page([pid1, pid2], pid1.to_string()), [pid2.to_string()])
  assert_eq(cursor_page([k1, k2], k1.to_string()), [k2.to_string()])
  assert_eq(cursor_page([x1, x2], x1.to_string()), [x2.to_string()])
  assert_eq(cursor_page([f1, f2], f1.to_string()), [f2.to_string()])
}
