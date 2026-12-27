// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Unified cross-family contract for time-ordered distributed identifiers
/// (`Uuid`, `Ulid`, `Id[Tag]`, `TypeId`, `Ksuid`, `Xid`, `Flake`).
///
/// Implementations maintain big-endian byte order and canonical lexicographic
/// text order aligned with chronological emission order.
pub(open) trait SortableId {
  /// Raw big-endian wire bytes of the identifier.
  fn as_bytes(Self) -> Bytes
  /// Embedded Unix timestamp in milliseconds, or `None` when the identifier
  /// carries no timestamp.
  fn timestamp_ms(Self) -> Int64?
  /// Canonical lexicographically sortable text form.
  fn encode_text(Self) -> String
  /// Write the canonical text form into a caller-supplied mutable byte slice
  /// without intermediate heap allocation, returning the bytes written.
  fn encode_into(Self, @slice.MutByteSlice) -> Int32 raise Refused
}

///|
pub impl SortableId for Uuid with fn as_bytes(self) {
  self.bytes()
}

///|
pub impl SortableId for Uuid with fn timestamp_ms(self) {
  match self.version() {
    Some(7) => Some(self.time())
    Some(1) | Some(6) => Some((self.time() - gregorian_offset) / 10_000L)
    _ => None
  }
}

///|
pub impl SortableId for Uuid with fn encode_text(self) {
  self.to_string()
}

///|
pub impl SortableId for Uuid with fn encode_into(self, dst) {
  Uuid::encode_into(self, dst)
}

///|
/// Deterministic bridge adapting any `@moonrand/contract.Rng` into a
/// `@moonseed.Source`, so splittable PRNG streams drive every identifier
/// generator identically across all four backends.
pub struct RandSource[R] {
  rng : R
}

///|
/// Wrap a `@moonrand/contract.Rng` as a `@moonseed.Source`.
pub fn[R] RandSource::new(rng : R) -> RandSource[R] {
  { rng, }
}

///|
/// Access the wrapped random generator.
pub fn[R] RandSource::inner(self : RandSource[R]) -> R {
  self.rng
}

///|
/// Convenience constructor wrapping any `@moonrand/contract.Rng` as a
/// `@moonseed.Source`.
pub fn[R] source_of(rng : R) -> RandSource[R] {
  RandSource::new(rng)
}

///|
pub impl[R : @contract.Rng] @moonseed.Source for RandSource[R] with fn fill(
  self,
  buf,
) {
  self.rng.fill(buf)
}
