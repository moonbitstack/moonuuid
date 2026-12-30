<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/header-dark.svg">
  <img src=".github/assets/header-light.svg" alt="moonuuid — read any spelling, write the canonical one">
</picture>

**[Home](https://moonbitstack.github.io/moonuuid/)** ·
[Guide](https://moonbitstack.github.io/moonuuid/guide.html) ·
[API](https://moonbitstack.github.io/moonuuid/api.html) ·
[Anatomy](https://moonbitstack.github.io/moonuuid/showcase.html) ·
[mooncakes](https://mooncakes.io/docs/moonbitstack/moonuuid)

Distributed unique and time-sortable identifiers for MoonBit: RFC 9562 UUIDs (`v1`–`v8`, `nil`, `max`), 128-bit `ULID`, phantom-typed `TypeID`, 160-bit `KSUID`, 96-bit `Xid`, parameterized 64-bit `Snowflake` / `Sonyflake` / `TSID`, and unbiased `NanoID` / SHA-3 `Cuid2`. Clocks, node IDs, and entropy sources are always injected explicitly, so the same code runs deterministically across `wasm`, `wasm-gc`, `js`, and `native`.

```moonbit
let id = @moonuuid.parse("{C232AB00-9414-11EC-B3C8-9F6BDECED846}")
assert_eq(id.to_string(), "c232ab00-9414-11ec-b3c8-9f6bdeced846")
assert_eq(id.version(), Some(1))
assert_eq(id.node(), 175285648414790L)
```

## Install

```bash
moon add moonbitstack/moonuuid
moon add moonbitstack/moonseed   # the random source a generator draws from
```

## Packages

| Package | Contents |
|:--|:--|
| `moonbitstack/moonuuid` | RFC 9562 `Uuid` (`v1`–`v8`, `v8_sha256`, `v8_sharded`), `Generator`, `@moonknob` `GenConfig` (`DriftPolicy`, `SubsecMode`), `MutByteSlice` `encode_into`, `parse_utf8`, `base64url`/`base58`, `RandSource`, and `SortableId` |
| `moonbitstack/moonuuid/ulid` | 128-bit `Ulid`, Crockford Base32 codec, monotonic 80-bit `UlidGenerator`, and $O(1)$ `to_uuid`/`of_uuid` bijection |
| `moonbitstack/moonuuid/typeid` | TypeID v0.3 dynamic `TypeId`, open `IdPrefix` trait, and zero-overhead compile-time phantom-typed `Id[Tag]` |
| `moonbitstack/moonuuid/ksuid` | 160-bit Base62 `Ksuid` (`segmentio/ksuid`) and 96-bit Base32hex `Xid` / `XidGenerator` (`rs/xid`) |
| `moonbitstack/moonuuid/flake` | Open `FlakeLayout` (`snowflake`, `sonyflake`, `tsid`, `custom`), 64-bit `Flake`, TSID/Base62 codecs, and `FlakeGenerator` |
| `moonbitstack/moonuuid/nanoid` | Zero-bias bitmask rejection `nanoid`, collision estimators (`collision_days`, `recommended_length`), and SHA-3 `Cuid2Generator` |
| `moonbitstack/moonuuid/laws` | Seven Z3 formal proof obligations (`moon prove src/laws`) |

## The UUID versions

| Version | Made from | Function | Sorts by time |
|:--:|:--|:--|:--:|
| 1 | timestamp, clock sequence, node | `v1(ticks~, clock_seq~, node~)` · `gen.v1(node~)` | |
| 3 | MD5 of a namespace and a name | `v3(space, name)` | |
| 4 | 122 random bits | `v4(random)` · `gen.v4()` | |
| 5 | SHA-1 of a namespace and a name | `v5(space, name)` | |
| 6 | version 1's fields, high time bits first | `v6(ticks~, clock_seq~, node~)` · `gen.v6(node~)` | ✓ |
| 7 | Unix milliseconds, sub-ms counter or 12-bit fraction, random tail | `v7(millis~, random)` · `gen.v7()` · `gen.v7_batch(n)` | ✓ |
| 8 | custom 122 bits, SHA-256 name-based, or sharded time-ordered | `v8(custom)` · `v8_sha256(space, name)` · `v8_sharded(...)` | ✓ (sharded) |

`ticks_of(unix_nanos)` turns nanoseconds since 1970 into the 100-nanosecond intervals since 1582 that versions 1 and 6 count. The namespaces are `namespace_dns`, `namespace_url`, `namespace_oid` and `namespace_x500`; `nil` and `max` are all zeros and all ones.

## Quick start

```moonbit
// Name-based ids are the same every time (SHA-1 v5 or SHA-256 v8).
let page = @moonuuid.v5(@moonuuid.namespace_url, "https://example.org/")
assert_eq(page.version(), Some(5))
let sha256_id = @moonuuid.v8_sha256(@moonuuid.namespace_dns, b"www.example.com")
assert_eq(sha256_id.to_string(), "5c146b14-3c52-8afd-938a-375d0df1fbf6")

// Time-ordered ids from a generator over your clock and randomness.
let gen = @moonuuid.Generator::new(
  clock=() => (@env.now() * 1_000_000UL).reinterpret_as_int64(),
  random=@system.source,
  drift=@moonuuid.BorrowCounter,
  subsec=@moonuuid.Frac12,
)
let row = gen.v7()
println(row)
```

## Reading, writing, and zero-allocation codecs

`parse` and `parse_utf8` accept canonical, compact hex, `{braced}`, and `urn:uuid:` spellings in any case. `encode_into(dst, format?)` writes directly into a `@slice.MutByteSlice` without allocating a `String`, and `to_base64url` / `to_base58` emit compact 22-character encodings via `@moonbase`.

```moonbit
assert_eq(
  @moonuuid.parse("6ba7b8109dad11d180b400c04fd430c8"),
  @moonuuid.parse_utf8(b"urn:uuid:6ba7b810-9dad-11d1-80b4-00c04fd430c8"),
)
let buf = @slice.MutByteSlice::alloc(36)
let written = @moonuuid.namespace_dns.encode_into(buf)
assert_eq(written, 36)
assert_eq(
  @moonuuid.Uuid::of_base64url(@moonuuid.namespace_dns.to_base64url()),
  @moonuuid.namespace_dns,
)
```

## Modern sortable and short ID families

```moonbit
// ULID <-> UUID O(1) order-preserving bijection
let u = @ulid.parse("01ARZ3NDEKTSV4RRFFQ69G5FAV")
assert_eq(@ulid.Ulid::of_uuid(u.to_uuid()), u)

// TypeID v0.3 dynamic & compile-time phantom-typed prefixes
let tid = @typeid.parse("user_01h455vb4pex5vsknk084sn02q")
assert_eq(tid.prefix(), "user")

// 160-bit KSUID & 96-bit Xid
let k = @ksuid.parse("0ujtsYcgvSTl8PAuAdqWYSMnLOv")
assert_eq(k.timestamp_sec(), 1507608047L)
let x = @ksuid.Xid::parse("9m4e2mr0ui3e8a215n4g")
assert_eq(x.machine(), 0x60f486)

// 64-bit Snowflake / Sonyflake / TSID
let fgen = @flake.FlakeGenerator::new(
  clock=() => 1_761_350_400_000_000_000L,
  node=7L,
  layout=@flake.tsid,
)
let f = fgen.next()
assert_eq(f.node(), 7L)

// Unbiased NanoID & SHA-3 Cuid2 over deterministic moonrand seed
let rng = @moonuuid.source_of(@moonrand.seeded(b"moonuuid-readme-seed-00000000001"))
let short = @nanoid.nanoid(size=16, alphabet=@nanoid.NoLookalikes, random=rng)
assert_eq(short.length(), 16)
let cgen = @nanoid.Cuid2Generator::new(
  clock=() => 1_761_350_400_000_000_000L,
  random=rng,
  fingerprint="api-01",
)
assert_true(@nanoid.is_cuid(cgen.next()))
```

## Errors

| `Refused` | `error_class()` | When |
|:--|:--|:--|
| `Malformed(at~, reason~)` | `InvalidInput` | invalid text, prefix, bit layout, or alphabet |
| `Size(want~, got~)` | `InvalidInput` | byte slice or buffer of the wrong length |
| `Random(why)` | `Unavailable` | random source failed or ran dry |
| `Exceeded(reason~)` | `Exceeded` | counter overflow or backward clock drift past tolerance |

## Runnable examples and verification

- `moon run src/examples/01-ids` — clock and random source injection
- `moon run src/examples/02-tour` — tour of RFC 9562 features
- `moon prove src/laws` — 7 Z3 formal theorems (`UNSAT`)
- CI checks all 4 targets across `ubuntu-26.04`, `macos-26`, and `windows-2025`, plus cross-language interop (`Go`, `Rust`, `Python`), snippet compilation, and mutation testing (`scripts/mutation_check.py`).

## Conformance

CI (`.github/workflows/ci.yml`) runs across `ubuntu-26.04`, `macos-26`, and `windows-2025`:

- `moon check --target all --deny-warn`, `moon build --target all`, and `moon test --target all`
- Native execution of `src/examples/*`, `moon fmt` cleanliness, `moon info --target all` interface sync, `agentskills validate`, `scripts/check_snippets.py`, and `scripts/mutation_check.py` (Linux)
- `interop` job on `ubuntu-26.04`: `scripts/check_interop.py` cross-implementation round-trips (MoonBit, Go, Rust, Python), `scripts/gen_vectors.py go` / `rust` vector checks against `src/go_test.mbt` and `src/rust_test.mbt`, and `moon prove src/laws` with Z3

## Licence

Apache-2.0. See [LICENSE](LICENSE).
