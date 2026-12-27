name = "moonbitstack/moonuuid"

version = "0.4.0"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonuuid"

license = "Apache-2.0"

keywords = [
  "uuid",
  "guid",
  "identifier",
  "id",
  "unique-id",
  "rfc9562",
  "rfc4122",
  "uuidv1",
  "uuidv3",
  "uuidv4",
  "uuidv5",
  "uuidv6",
  "uuidv7",
  "uuidv8",
  "uuid-parser",
  "uuid-generator",
  "time-ordered",
  "sortable-id",
  "name-based",
  "guid-format",
  "little-endian",
  "uuid-rs",
  "ulid",
  "typeid",
  "ksuid",
  "xid",
  "snowflake",
  "sonyflake",
  "tsid",
  "nanoid",
  "cuid2",
]

description = "Distributed unique and time-sortable identifiers: RFC 9562 UUID v1-v8, ULID, TypeID, KSUID, Xid, Snowflake/Sonyflake/TSID, NanoID, and Cuid2."

source = "src"

import {
  "moonbitstack/mooncrypt@0.8.0",
  "moonbitstack/moonseed@0.3.0",
  "moonbitstack/moonbase@0.8.0",
  "moonbitstack/moonvar@0.5.0",
  "moonbitstack/moonknob@0.5.0",
  "moonbitstack/moonrand@0.4.0",
}

preferred_target = "wasm-gc"
