// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Ordering of the node and sequence segments below the leading timestamp in a
/// 64-bit flake identifier.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum FieldOrder {
  /// `timestamp | node | sequence` (Twitter Snowflake, Java TSID).
  TimeNodeSeq
  /// `timestamp | sequence | node` (Sonyflake).
  TimeSeqNode
}

///|
pub extend FieldOrder with Eq::{equal, not_equal}

///|
pub extend FieldOrder with Compare::{compare, lt, le, ge, gt}

///|
pub extend FieldOrder with Hash::{hash, hash_combine}

///|
pub extend FieldOrder with Debug::{to_repr}

///|
pub extend FieldOrder with ToJson::{to_json}

///|
pub extend FieldOrder with FromJson::{from_json}

///|
pub impl Show for FieldOrder with fn output(self, logger) {
  match self {
    TimeNodeSeq => logger.write_string("TimeNodeSeq")
    TimeSeqNode => logger.write_string("TimeSeqNode")
  }
}

///|
pub extend FieldOrder with Show::{output, to_string}

///|
/// Open bitfield descriptor for 64-bit non-negative time-ordered identifiers
/// (Twitter Snowflake, Sonyflake, Java TSID, or custom sharded layouts).
#derive(Eq, Compare, Hash, Debug)
struct FlakeLayout {
  epoch_ms : Int64
  unit_ms : Int64
  time_bits : Int32
  node_bits : Int32
  seq_bits : Int32
  order : FieldOrder
}

///|
pub extend FlakeLayout with Eq::{equal, not_equal}

///|
pub extend FlakeLayout with Compare::{compare, lt, le, ge, gt}

///|
pub extend FlakeLayout with Hash::{hash, hash_combine}

///|
pub extend FlakeLayout with Debug::{to_repr}

///|
/// Classic Twitter Snowflake layout: 41-bit ms timestamp (epoch
/// 2010-11-04T01:42:54.657Z) + 10-bit node + 12-bit sequence (63 bits).
pub let snowflake : FlakeLayout = {
  epoch_ms: 1_288_834_974_657L,
  unit_ms: 1L,
  time_bits: 41,
  node_bits: 10,
  seq_bits: 12,
  order: TimeNodeSeq,
}

///|
/// Sonyflake layout: 39-bit 10ms tick timestamp (epoch 2014-09-01T00:00:00Z) +
/// 8-bit sequence + 16-bit machine ID (63 bits).
pub let sonyflake : FlakeLayout = {
  epoch_ms: 1_409_529_600_000L,
  unit_ms: 10L,
  time_bits: 39,
  node_bits: 16,
  seq_bits: 8,
  order: TimeSeqNode,
}

///|
/// Java TSID layout: 42-bit ms timestamp field (epoch 2020-01-01T00:00:00Z,
/// sign bit kept 0 so values stay non-negative `Int64`) + 10-bit node + 12-bit
/// counter/sequence.
pub let tsid : FlakeLayout = {
  epoch_ms: 1_577_836_800_000L,
  unit_ms: 1L,
  time_bits: 42,
  node_bits: 10,
  seq_bits: 12,
  order: TimeNodeSeq,
}

///|
/// Construct and validate a custom non-negative 63-bit `FlakeLayout`:
/// `unit_ms > 0`, `time_bits >= 1`, `node_bits >= 0`, `seq_bits >= 1`, and
/// `time_bits + node_bits + seq_bits == 63`.
pub fn FlakeLayout::custom(
  epoch_ms~ : Int64,
  unit_ms~ : Int64 = 1L,
  time_bits~ : Int32,
  node_bits~ : Int32,
  seq_bits~ : Int32,
  order~ : FieldOrder = TimeNodeSeq,
) -> FlakeLayout raise @moonuuid.Refused {
  if unit_ms <= 0L {
    raise @moonuuid.Malformed(at=0, reason="flake unit_ms must be positive")
  }
  if time_bits < 1 || node_bits < 0 || seq_bits < 1 {
    raise @moonuuid.Malformed(
      at=0,
      reason="flake bit widths must satisfy time>=1, node>=0, seq>=1",
    )
  }
  if time_bits + node_bits + seq_bits != 63 {
    raise @moonuuid.Malformed(
      at=0,
      reason="flake bit widths must sum to 63, got \{time_bits + node_bits + seq_bits}",
    )
  }
  { epoch_ms, unit_ms, time_bits, node_bits, seq_bits, order, }
}

///|
/// Custom Unix millisecond epoch of this layout.
pub fn FlakeLayout::epoch_ms(self : FlakeLayout) -> Int64 {
  self.epoch_ms
}

///|
/// Milliseconds per timestamp tick (`1` for Snowflake/TSID, `10` for Sonyflake).
pub fn FlakeLayout::unit_ms(self : FlakeLayout) -> Int64 {
  self.unit_ms
}

///|
/// Configured timestamp field width in bits.
pub fn FlakeLayout::time_bits(self : FlakeLayout) -> Int32 {
  self.time_bits
}

///|
/// Configured node/shard field width in bits.
pub fn FlakeLayout::node_bits(self : FlakeLayout) -> Int32 {
  self.node_bits
}

///|
/// Configured sequence/counter field width in bits.
pub fn FlakeLayout::seq_bits(self : FlakeLayout) -> Int32 {
  self.seq_bits
}

///|
/// Ordering of node and sequence fields.
pub fn FlakeLayout::order(self : FlakeLayout) -> FieldOrder {
  self.order
}

///|
fn mask_bits(bits : Int32) -> Int64 {
  if bits <= 0 {
    0L
  } else {
    (1L << bits) - 1L
  }
}

///|
/// Maximum timestamp ticks keeping sign bit 63 clear (`>= 0`).
pub fn FlakeLayout::max_time(self : FlakeLayout) -> Int64 {
  let effective = 63 - self.node_bits - self.seq_bits
  mask_bits(if effective < self.time_bits { effective } else { self.time_bits })
}

///|
/// Maximum valid node identifier for this layout.
pub fn FlakeLayout::max_node(self : FlakeLayout) -> Int64 {
  mask_bits(self.node_bits)
}

///|
/// Maximum valid sequence number within one tick for this layout.
pub fn FlakeLayout::max_seq(self : FlakeLayout) -> Int64 {
  mask_bits(self.seq_bits)
}

///|
/// Pack `(ticks, node, seq)` into a non-negative 64-bit integer.
pub fn FlakeLayout::pack(
  self : FlakeLayout,
  ticks~ : Int64,
  node~ : Int64,
  seq~ : Int64,
) -> Int64 raise @moonuuid.Refused {
  if ticks < 0L || ticks > self.max_time() {
    raise @moonuuid.Exceeded(reason="flake timestamp ticks out of layout range")
  }
  if node < 0L || node > self.max_node() {
    raise @moonuuid.Exceeded(reason="flake node out of layout range")
  }
  if seq < 0L || seq > self.max_seq() {
    raise @moonuuid.Exceeded(reason="flake sequence out of layout range")
  }
  let time_shift = self.node_bits + self.seq_bits
  match self.order {
    TimeNodeSeq => (ticks << time_shift) | (node << self.seq_bits) | seq
    TimeSeqNode => (ticks << time_shift) | (seq << self.node_bits) | node
  }
}

///|
/// Unpack a non-negative 64-bit flake integer into `(ticks, node, seq)`.
pub fn FlakeLayout::unpack(
  self : FlakeLayout,
  raw : Int64,
) -> (Int64, Int64, Int64) {
  let u = raw.reinterpret_as_uint64()
  let time_shift = self.node_bits + self.seq_bits
  let ticks = (u >> time_shift).reinterpret_as_int64()
  match self.order {
    TimeNodeSeq => {
      let seq = (u & mask_bits(self.seq_bits).reinterpret_as_uint64()).reinterpret_as_int64()
      let node = ((u >> self.seq_bits) &
      mask_bits(self.node_bits).reinterpret_as_uint64()).reinterpret_as_int64()
      (ticks, node, seq)
    }
    TimeSeqNode => {
      let node = (u & mask_bits(self.node_bits).reinterpret_as_uint64()).reinterpret_as_int64()
      let seq = ((u >> self.node_bits) &
      mask_bits(self.seq_bits).reinterpret_as_uint64()).reinterpret_as_int64()
      (ticks, node, seq)
    }
  }
}
