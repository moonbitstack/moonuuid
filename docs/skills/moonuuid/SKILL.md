---
name: moonuuid
description: "Make, parse, format, and sort distributed unique identifiers in MoonBit with moonbitstack/moonuuid: RFC 9562 UUID v1-v8 (including SHA-256 and sharded v8), ULID, phantom-typed TypeID, KSUID, Xid, 64-bit Snowflake/Sonyflake/TSID, unbiased NanoID, and SHA-3 Cuid2 with explicit clock and entropy injection. Use when code needs time-ordered primary keys, type-safe prefixed IDs, zero-allocation formatting, deterministic test IDs, or cross-language UUID interop."
---

# moonuuid

```bash
moon add moonbitstack/moonuuid
moon add moonbitstack/moonseed   # random source for generators
```

```moonbit
// moon.pkg
import {
  "moonbitstack/moonuuid",
  "moonbitstack/moonuuid/ulid",
  "moonbitstack/moonuuid/typeid",
  "moonbitstack/moonuuid/ksuid",
  "moonbitstack/moonuuid/flake",
  "moonbitstack/moonuuid/nanoid",
  "moonbitstack/moonseed/system",
}
```

## Pick an identifier family

- Standard 128-bit time-ordered database key: UUIDv7 via `@moonuuid.Generator` (`gen.v7()`, `gen.v7_batch(n)`).
- Stable hash-derived key from a name: `@moonuuid.v8_sha256(space, bytes)` (modern SHA-256) or `@moonuuid.v5(space, text)` (SHA-1).
- 26-char Crockford Base32 time-ordered ID interchangeable with UUID: `@ulid.Ulid` / `@ulid.UlidGenerator`.
- Prefixed, compile-time entity-safe key (`user_01h455...`): `@typeid.Id[Tag]` with `IdPrefix` or dynamic `@typeid.TypeId`.
- 64-bit `BIGINT`-friendly positive ordered integer: `@flake.FlakeGenerator` with `@flake.snowflake`, `@flake.sonyflake`, `@flake.tsid`, or `FlakeLayout::custom`.
- 160-bit Base62 or 96-bit compact wire ID: `@ksuid.Ksuid` or `@ksuid.Xid`.
- Short URL-safe random token: `@nanoid.nanoid` (unbiased bitmask rejection) or `@nanoid.Cuid2Generator` (SHA-3, always starts with `[a-z]`).

## Time-ordered UUIDv7 with drift policy and sub-ms precision

```moonbit
fn keys() -> @moonuuid.Generator {
  @moonuuid.Generator::new(
    clock=() => (@env.now() * 1_000_000UL).reinterpret_as_int64(),
    random=@system.source,
    drift=@moonuuid.Refuse(50_000_000L), // tolerate <= 50ms rollback
    subsec=@moonuuid.Frac12, // RFC 9562 §6.2 Method 3
  )
}

fn next_key(gen : @moonuuid.Generator) -> String raise @moonuuid.Refused {
  gen.v7().to_string()
}
```

For deterministic tests, wrap any `@moonrand` PRNG via `@moonuuid.source_of(@moonrand.seeded(...))` or use `@moonseed.Replay::new(...)`.

## Phantom-typed TypeID (`Id[Tag]`)

```moonbit
enum UserTag {}

impl @typeid.IdPrefix for UserTag with fn prefix() {
  "user"
}

fn make_user_id(
  gen : @moonuuid.Generator,
) -> @typeid.Id[UserTag] raise @moonuuid.Refused {
  @typeid.Id::new(gen)
}
```

## Zero-allocation formatting and `SortableId`

```moonbit
fn format_sortable(
  id : &@moonuuid.SortableId,
  dst : @slice.MutByteSlice,
) -> Int32 raise @moonuuid.Refused {
  id.encode_into(dst)
}
```

`Uuid`, `Ulid`, `Id[Tag]`, `TypeId`, `Ksuid`, `Xid`, and `Flake` all implement `@moonuuid.SortableId` (`as_bytes`, `timestamp_ms`, `encode_text`, `encode_into`).

## Reading and compact encodings

```moonbit
fn describe(text : String) -> String raise @moonuuid.Refused {
  let id = @moonuuid.parse(text)
  let version = match id.version() {
    Some(v) => v.to_string()
    None => "none"
  }
  "\{id.to_string()} version \{version} b64url=\{id.to_base64url()}"
}
```

## Things that catch people out

- Nothing reads an OS clock, host MAC address, PID, or global RNG implicitly: pass `clock`, `random`, `node`/`machine`/`pid`, and `fingerprint` explicitly.
- `DriftPolicy` chooses between `StepForward`, `BorrowCounter`, and `Refuse(max_drift_ns)`; excessive drift or counter saturation raises `Refused::Exceeded` (`error_class() == Exceeded`).
- `ULID` decoding is case-insensitive with Crockford aliases (`I/L -> 1`, `O -> 0`), whereas `TypeID` v0.3 suffixes are strictly lowercase without aliases; both reject first characters above `'7'` to prevent 128-bit overflow.
- `FlakeLayout::custom` enforces `time_bits + node_bits + seq_bits == 63`, guaranteeing every `Flake` stays a non-negative `Int64`.
