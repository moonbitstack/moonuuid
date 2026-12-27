/**
 * The guide, as data. Every block is a program that compiles against this
 * package, and every `out` is copied from a real run of it.
 */

export const sections = [
  {
    id: "install",
    no: "01",
    title: "Install",
    body: `<p>Add the package, then import it where you use it. The module is
      <code>moonbitstack/moonuuid</code>, and the import brings it in as
      <code>@moonuuid</code>.</p>`,
    blocks: [
      { lang: "shell", code: `moon add moonbitstack/moonuuid`, caption: "shell" },
      {
        lang: "moonbit",
        caption: "moon.pkg",
        code: `import {
  "moonbitstack/moonuuid",
}`,
      },
    ],
  },
  {
    id: "read",
    no: "02",
    title: "Read one",
    body: `<p><code>parse</code> takes text and returns a <code>Uuid</code>. Text that is not an
      identifier comes back as a <code>Refused</code>, so a function that parses has to say
      what it does with that. <code>fn main raise</code> lets the refusal out.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  let id = @moonuuid.parse("c232ab00-9414-11ec-b3c8-9f6bdeced846")
  println(id)
}`,
        out: `c232ab00-9414-11ec-b3c8-9f6bdeced846`,
      },
    ],
  },
  {
    id: "spellings",
    no: "03",
    title: "Every spelling",
    body: `<p>Hyphens are optional. Case does not matter. Braces and the
      <code>urn:uuid:</code> prefix are set aside before the digits are read.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  for text in [
    "c232ab00-9414-11ec-b3c8-9f6bdeced846",
    "C232AB00941411ECB3C89F6BDECED846",
    "{C232AB00-9414-11EC-B3C8-9F6BDECED846}",
    "urn:uuid:c232ab00-9414-11ec-b3c8-9f6bdeced846",
  ] {
    println(@moonuuid.parse(text))
  }
}`,
        out: `c232ab00-9414-11ec-b3c8-9f6bdeced846
c232ab00-9414-11ec-b3c8-9f6bdeced846
c232ab00-9414-11ec-b3c8-9f6bdeced846
c232ab00-9414-11ec-b3c8-9f6bdeced846`,
      },
    ],
  },
  {
    id: "write",
    no: "04",
    title: "Write it back",
    body: `<p><code>to_string</code> gives the canonical form. <code>hex</code> drops the
      hyphens. <code>urn</code> adds the prefix. All three write lowercase. For the order
      Windows and COM keep a GUID in, <code>bytes_le</code> writes the same 16 bytes with the
      first three fields little-endian, and <code>Uuid::of_bytes_le</code> reads them back.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  let id = @moonuuid.parse("c232ab00-9414-11ec-b3c8-9f6bdeced846")
  println(id.to_string())
  println(id.hex())
  println(id.urn())
}`,
        out: `c232ab00-9414-11ec-b3c8-9f6bdeced846
c232ab00941411ecb3c89f6bdeced846
urn:uuid:c232ab00-9414-11ec-b3c8-9f6bdeced846`,
      },
    ],
  },
  {
    id: "fields",
    no: "05",
    title: "Look inside",
    body: `<p>An identifier answers with the fields its bits name. <code>time</code> is
      100-nanosecond intervals since 1582 for versions 1 and 6, and milliseconds since
      1970 for version 7. <code>version</code> is <code>None</code> when the variant is not
      RFC 9562's, where the version bits mean nothing.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  let id = @moonuuid.parse("c232ab00-9414-11ec-b3c8-9f6bdeced846")
  println(id.version())    // Some(1)
  println(id.variant())    // Rfc
  println(id.time())       // 138648505420000000
  println(id.clock_seq())  // 13256
  println(id.node())       // 175285648414790
}`,
        out: `Some(1)
Rfc
138648505420000000
13256
175285648414790`,
      },
    ],
  },
  {
    id: "generator",
    no: "06",
    title: "A clock and a random source",
    body: `<p>The library never reaches for the clock or for randomness.
      <code>Generator::new</code> takes a clock that gives nanoseconds since 1970 and a
      random source, a moonseed <code>Source</code>: <code>@system.source</code> from
      <code>moonseed/system</code> in a program. It keeps what the time-based versions need
      between calls. Here the clock is fixed and the source replays fixed bytes, so every
      run prints the same lines.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  let gen = @moonuuid.Generator::new(
    clock=() => 1_761_350_400_000_000_000L,
    random=@moonseed.Replay::new(Bytes::makei(64, i => (i * 37 + 11).to_byte())),
  )
  println(gen.v4())
}`,
        out: `0b30557a-9fc4-490e-b358-7da2c7ec1136`,
      },
      {
        lang: "moonbit",
        code: `fn main raise {
  let gen = @moonuuid.Generator::new(
    clock=() => 1_761_350_400_000_000_000L,
    random=@moonseed.Replay::new(Bytes::makei(64, i => (i * 37 + 11).to_byte())),
  )
  for _ in 0..<3 {
    println(gen.v7())
  }
}`,
        out: `019a18aa-3800-74c1-957a-9fc4e90e3358
019a18aa-3800-74c1-957a-9fc57da2c7ec
019a18aa-3800-74c1-957a-9fc611365b80`,
        note: `Within one millisecond the counter goes up with a fresh random tail. A clock
          that steps back uses the millisecond after the last one, so the order holds.`,
      },
    ],
  },
  {
    id: "time",
    no: "07",
    title: "Time-based, field by field",
    body: `<p><code>ticks_of</code> turns nanoseconds since 1970 into the 100-nanosecond
      intervals since 1582 that versions 1 and 6 count. Version 6 lays the timestamp's
      high bits first, so identifiers sort in the order they were made; version 1 keeps
      the older layout.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main {
  let ticks = @moonuuid.ticks_of(1_761_350_400_000_000_000L)
  println(@moonuuid.v1(ticks~, clock_seq=0x2A3B, node=0x001A2B3C4D5EL))
  println(@moonuuid.v6(ticks~, clock_seq=0x2A3B, node=0x001A2B3C4D5EL))
}`,
        out: `8cacc000-b135-11f0-aa3b-001a2b3c4d5e
1f0b1358-cacc-6000-aa3b-001a2b3c4d5e`,
      },
    ],
  },
  {
    id: "names",
    no: "08",
    title: "From a name",
    body: `<p>Versions 3 and 5 hash a namespace and a name: MD5 for version 3, SHA-1 for
      version 5. The same pair always gives the same identifier. The name is hashed as
      UTF-8, so text in any language is fine.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main {
  println(@moonuuid.v5(@moonuuid.namespace_url, "https://example.org/"))
  println(@moonuuid.v5(@moonuuid.namespace_dns, "李雷"))
}`,
        out: `527dda32-a0de-5105-a042-cb475b5f7d11
97ce974b-b58a-513c-994e-06af9b649d7f`,
        note: `namespace_dns, namespace_url, namespace_oid and namespace_x500 are the four
          namespaces RFC 9562 assigns.`,
      },
    ],
  },
  {
    id: "custom",
    no: "09",
    title: "Your own layout",
    body: `<p>Version 8 keeps 122 bits of the sixteen bytes you pass and writes only the
      version and variant over them, so the layout is yours.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  let custom = Bytes::makei(16, i => (i * 17 + 3).to_byte())
  println(@moonuuid.v8(custom))
}`,
        out: `03142536-4758-897a-8b9c-adbecfe0f102`,
      },
    ],
  },
  {
    id: "refused",
    no: "10",
    title: "When it refuses",
    body: `<p><code>Refused</code> says what was wrong. <code>Malformed</code> points at the
      character that stopped the parse; <code>Size</code> gives the two lengths.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main {
  try {
    ignore(@moonuuid.parse("not-a-uuid"))
  } catch {
    e => println(e)
  }
  try {
    ignore(@moonuuid.v4(Bytes::make(3, 0)))
  } catch {
    e => println(e)
  }
}`,
        out: `"n" is not a hexadecimal digit at 0
16 bytes wanted, 3 given`,
      },
    ],
  },
  {
    id: "json",
    no: "11",
    title: "JSON",
    body: `<p>An identifier writes itself as the canonical string, and reads any spelling
      back. This section needs <code>moonbitlang/core/json</code> in the package's
      imports.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  let id = @moonuuid.parse("c232ab00-9414-11ec-b3c8-9f6bdeced846")
  let j = Json(id)
  println(j.stringify())
  let back : @moonuuid.Uuid = @json.from_json(j)
  println(back)
}`,
        out: `"c232ab00-9414-11ec-b3c8-9f6bdeced846"
c232ab00-9414-11ec-b3c8-9f6bdeced846`,
      },
    ],
  },
  {
    id: "modern-v8",
    no: "12",
    title: "SHA-256 v8, drift policies, and zero-alloc codecs",
    body: `<p><code>v8_sha256</code> implements RFC 9562 Appendix B.2 using SHA-256,
      <code>v8_sharded</code> embeds a tenant shard key after a 48-bit millisecond timestamp,
      and <code>Generator::new</code> merges <code>DriftPolicy</code> and <code>SubsecMode</code>
      knobs via <code>@moonknob.Merge</code>. <code>encode_into</code> and <code>parse_utf8</code>
      read and write directly on byte slices without allocating strings.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  println(@moonuuid.v8_sha256(@moonuuid.namespace_dns, b"www.example.com"))
  let buf = @slice.MutByteSlice::alloc(36)
  ignore(@moonuuid.namespace_dns.encode_into(buf))
  println(@moonuuid.parse_utf8(buf.to_bytes()))
}`,
        out: `5c146b14-3c52-8afd-938a-375d0df1fbf6
6ba7b810-9dad-11d1-80b4-00c04fd430c8`,
      },
    ],
  },
  {
    id: "ulid-typeid",
    no: "13",
    title: "ULID and phantom-typed TypeID",
    body: `<p><code>moonuuid/ulid</code> provides 26-character Crockford Base32 ULIDs with
      O(1) order-preserving conversion to <code>Uuid</code>. <code>moonuuid/typeid</code>
      lifts entity prefixes into the type system via <code>Id[Tag]</code> and
      <code>IdPrefix</code>, preventing cross-entity key mixups at compile time.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  let u = @ulid.parse("01ARZ3NDEKTSV4RRFFQ69G5FAV")
  println(u.timestamp_ms())
  let tid = @typeid.parse("user_01h455vb4pex5vsknk084sn02q")
  println("\{tid.prefix()} -> \{tid.uuid()}")
}`,
        out: `1469922850259
user -> 01890a5d-ac96-774b-bcce-b302099a8057`,
      },
    ],
  },
  {
    id: "flake-ksuid-nanoid",
    no: "14",
    title: "KSUID, Xid, Flake, NanoID, and Cuid2",
    body: `<p>Subpackages <code>ksuid</code>, <code>flake</code>, and <code>nanoid</code>
      complete the identifier stack: 160-bit Base62 <code>Ksuid</code>, 96-bit <code>Xid</code>,
      parameterized 64-bit <code>Snowflake</code>/<code>Sonyflake</code>/<code>TSID</code>,
      unbiased bitmask-rejection <code>nanoid</code>, and SHA-3-512 <code>Cuid2Generator</code>.
      Every sortable type implements <code>@moonuuid.SortableId</code>.</p>`,
    blocks: [
      {
        lang: "moonbit",
        code: `fn main raise {
  let k = @ksuid.parse("0ujtsYcgvSTl8PAuAdqWYSMnLOv")
  let x = @ksuid.Xid::parse("9m4e2mr0ui3e8a215n4g")
  let f = @flake.Flake::of_int64(0x7FFFFFFFFFFFFFFFL, layout=@flake.tsid)
  println("\{k.timestamp_sec()} \{x.machine()} \{f.to_tsid_string()}")
}`,
        out: `1507608047 6354054 7ZZZZZZZZZZZZ`,
      },
    ],
  },
];
