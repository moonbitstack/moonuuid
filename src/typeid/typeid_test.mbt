// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
enum UserTag {}

///|
impl @typeid.IdPrefix for UserTag with fn prefix() {
  "user"
}

///|
enum OrderTag {}

///|
impl @typeid.IdPrefix for OrderTag with fn prefix() {
  "ord"
}

///|
test "TypeID v0.3 official valid vectors" {
  let valid : Array[(String, String, String)] = [
    ("00000000000000000000000000", "", "00000000-0000-0000-0000-000000000000"),
    ("00000000000000000000000001", "", "00000000-0000-0000-0000-000000000001"),
    ("00000000000000000000000010", "", "00000000-0000-0000-0000-000000000020"),
    ("0000000000000000000000001g", "", "00000000-0000-0000-0000-000000000030"),
    ("7zzzzzzzzzzzzzzzzzzzzzzzzz", "", "ffffffff-ffff-ffff-ffff-ffffffffffff"),
    (
      "prefix_00000000000000000000000000", "prefix", "00000000-0000-0000-0000-000000000000",
    ),
    (
      "user_01h455vb4pex5vsknk084sn02q", "user", "01890a5d-ac96-774b-bcce-b302099a8057",
    ),
    (
      "a_b_01h455vb4pex5vsknk084sn02q", "a_b", "01890a5d-ac96-774b-bcce-b302099a8057",
    ),
    (
      "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijk_00000000000000000000000000",
      "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijk", "00000000-0000-0000-0000-000000000000",
    ),
  ]
  for row in valid {
    let (raw, prefix, uuid_str) = row
    let parsed = @typeid.parse(raw)
    assert_eq(parsed.prefix(), prefix)
    assert_eq(parsed.uuid().to_string(), uuid_str)
    assert_eq(parsed.to_string(), raw)
    let rebuilt = @typeid.TypeId::of_uuid(prefix, @moonuuid.parse(uuid_str))
    assert_eq(rebuilt, parsed)
  }
}

///|
test "TypeID v0.3 official invalid vectors" {
  let invalid = [
    "", "PREFIX_00000000000000000000000000", "12345_00000000000000000000000000",
    "pre.fix_00000000000000000000000000", "pre-fix_00000000000000000000000000", "_prefix_00000000000000000000000000",
    "prefix__00000000000000000000000000", "a__b_00000000000000000000000000", "_00000000000000000000000000",
    "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijkl_00000000000000000000000000",
    "prefix_0000000000000000000000000", "prefix_000000000000000000000000000", "prefix_01H455VB4PEX5VSKNK084SN02Q",
    "prefix_01h455vb4pex5vsknk084sn02i", "prefix_01h455vb4pex5vsknk084sn02l", "prefix_01h455vb4pex5vsknk084sn02o",
    "prefix_01h455vb4pex5vsknk084sn02u", "prefix_80000000000000000000000000", "zzzzzzzzzzzzzzzzzzzzzzzzzz",
  ]
  for text in invalid {
    let res : Result[@typeid.TypeId, Error] = Ok(@typeid.parse(text)) catch {
      e => Err(e)
    }
    assert_true(res is Err(_))
  }
}

///|
test "Phantom-typed Id[Tag] enforces entity prefix and JSON round-trip" {
  let gen = @moonuuid.Generator::new(
    clock=() => 1_761_350_400_000_000_000L,
    random=@moonseed.Replay::new(Bytes::makei(64, i => (i * 19 + 5).to_byte())),
  )
  let u1 : @typeid.Id[UserTag] = @typeid.Id::new(gen)
  let u2 : @typeid.Id[UserTag] = @typeid.Id::new(gen)
  let o1 : @typeid.Id[OrderTag] = @typeid.Id::new(gen)
  assert_eq(u1.prefix(), "user")
  assert_eq(o1.prefix(), "ord")
  assert_true(u1 < u2)
  assert_true(u1.to_string() < u2.to_string())
  // Cross-prefix parsing is rejected at runtime while types prevent compile-time mixup
  let wrong : Result[@typeid.Id[UserTag], Error] = try {
    let parsed : @typeid.Id[UserTag] = @typeid.Id::parse(o1.to_string())
    Ok(parsed)
  } catch {
    e => Err(e)
  }
  assert_true(wrong is Err(_))
  let parsed : @typeid.Id[UserTag] = @typeid.Id::parse(u1.to_string())
  assert_eq(parsed, u1)
  // JSON round-trip
  let j = Json(u1)
  let from_j : @typeid.Id[UserTag] = @json.from_json(j)
  assert_eq(from_j, u1)
  // MutByteSlice zero-alloc write
  let buf = @slice.MutByteSlice::alloc(40)
  let n = u1.encode_into(buf)
  assert_eq(n, 31)
  let tid = u1.to_typeid()
  assert_eq(@typeid.Id::of_typeid(tid), u1)
}
