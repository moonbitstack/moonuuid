// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "KSUID official Go segmentio/ksuid reference vectors" {
  assert_eq(@ksuid.nil.to_string(), "000000000000000000000000000")
  assert_eq(@ksuid.max.to_string(), "aWgEPTl1tmebfsQzFP4bxwgy80V")
  let v1 = @ksuid.parse("0ujtsYcgvSTl8PAuAdqWYSMnLOv")
  assert_eq(v1.raw_timestamp(), 107608047U)
  assert_eq(v1.timestamp_sec(), 1507608047L)
  assert_eq(v1.to_string(), "0ujtsYcgvSTl8PAuAdqWYSMnLOv")
  let expected_bytes = b"\x06\x69\xf7\xef\xb5\xa1\xcd\x34\xb5\xf9\x9d\x11\x54\xfb\x68\x53\x34\x5c\x97\x35"
  assert_eq(v1.bytes(), expected_bytes)
  assert_eq(@ksuid.Ksuid::of_bytes(expected_bytes), v1)
  let v2 = @ksuid.parse("0ujzPyRiIAffAUT3iACxhiLoxF2")
  assert_eq(v2.timestamp_sec(), 1507610780L)
  assert_true(v1 < v2)
  assert_true(v1.to_string() < v2.to_string())
  // Overflow above 2^160 - 1 rejected
  let over : Result[@ksuid.Ksuid, Error] = Ok(
    @ksuid.parse("aWgEPTl1tmebfsQzFP4bxwgy80W"),
  ) catch {
    e => Err(e)
  }
  assert_true(over is Err(_))
  // Generate with explicit clock and Replay source
  let k = @ksuid.Ksuid::generate(
    clock=() => 1_700_000_000_000_000_000L,
    random=@moonseed.Replay::new(Bytes::make(16, b'\x42')),
  )
  assert_eq(k.timestamp_sec(), 1_700_000_000L)
  assert_eq(k.payload(), Bytes::make(16, b'\x42'))
  let buf = @slice.MutByteSlice::alloc(27)
  assert_eq(k.encode_into(buf), 27)
  let back : @ksuid.Ksuid = @json.from_json(Json(k))
  assert_eq(back, k)
}

///|
test "Xid official Go rs/xid reference vectors and generator" {
  let b1 = b"\x4d\x88\xe1\x5b\x60\xf4\x86\xe4\x28\x41\x2d\xc9"
  let x1 = @ksuid.Xid::of_bytes(b1)
  assert_eq(x1.to_string(), "9m4e2mr0ui3e8a215n4g")
  assert_eq(x1.timestamp_sec(), 1300816219L)
  assert_eq(x1.machine(), 0x60f486)
  assert_eq(x1.pid(), 0xe428)
  assert_eq(x1.counter(), 0x412dc9)
  assert_eq(@ksuid.Xid::parse("9m4e2mr0ui3e8a215n4g"), x1)
  let b3 = b"\x00\x00\x00\x00\xaa\xbb\xcc\xdd\xee\x00\x00\x01"
  assert_eq(@ksuid.Xid::of_bytes(b3).to_string(), "0000005anf6drrg0000g")
  assert_eq(@ksuid.xid_nil.to_string(), "00000000000000000000")
  assert_eq(@ksuid.xid_max.to_string(), "vvvvvvvvvvvvvvvvvvvg")
  assert_eq(@ksuid.Xid::parse("vvvvvvvvvvvvvvvvvvvg"), @ksuid.xid_max)
  // Non-zero trailing padding bits rejected
  let bad_pad : Result[@ksuid.Xid, Error] = Ok(
    @ksuid.Xid::parse("9m4e2mr0ui3e8a215n41"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_pad is Err(_))
  // Stateful XidGenerator with explicit clock, machine, pid, random start counter
  let gen = @ksuid.XidGenerator::from_random(
    clock=() => 1_761_350_400_000_000_000L,
    machine=0x123456,
    pid=0x789A,
    random=@moonseed.Replay::new(b"\xFF\xFF\xFE"),
  )
  let g1 = gen.next()
  let g2 = gen.next()
  let g3 = gen.next()
  assert_eq(g1.counter(), 0xFFFFFE)
  assert_eq(g2.counter(), 0xFFFFFF)
  assert_eq(g3.counter(), 0)
  assert_eq(g1.machine(), 0x123456)
  assert_eq(g1.pid(), 0x789A)
  let buf = @slice.MutByteSlice::alloc(20)
  assert_eq(g1.encode_into(buf), 20)
  let back : @ksuid.Xid = @json.from_json(Json(g1))
  assert_eq(back, g1)
}
