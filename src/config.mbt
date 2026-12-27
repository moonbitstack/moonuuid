// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// How a monotonic generator responds when the supplied clock moves backward.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum DriftPolicy {
  /// Step to the tick after the last emitted timestamp (`prev + 1`), keeping
  /// identifiers strictly increasing without borrowing counter space.
  StepForward
  /// Stay on the previous tick and keep incrementing the sub-tick counter
  /// until it saturates.
  BorrowCounter
  /// Reject backward clock jumps strictly greater than `max_drift_ns`
  /// nanoseconds with `Refused::Exceeded`; smaller regressions borrow the
  /// sub-tick counter on the previous tick.
  Refuse(Int64)
}

///|
pub extend DriftPolicy with Eq::{equal, not_equal}

///|
pub extend DriftPolicy with Compare::{compare, lt, le, ge, gt}

///|
pub extend DriftPolicy with Hash::{hash, hash_combine}

///|
pub extend DriftPolicy with Debug::{to_repr}

///|
pub extend DriftPolicy with ToJson::{to_json}

///|
pub extend DriftPolicy with FromJson::{from_json}

///|
pub impl Show for DriftPolicy with fn output(self, logger) {
  match self {
    StepForward => logger.write_string("StepForward")
    BorrowCounter => logger.write_string("BorrowCounter")
    Refuse(ns) => logger.write_string("Refuse(\{ns})")
  }
}

///|
pub extend DriftPolicy with Show::{output, to_string}

///|
/// How sub-millisecond ordering is laid out inside UUIDv7 `rand_a` and `rand_b`
/// (RFC 9562 §6.2).
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum SubsecMode {
  /// RFC 9562 §6.2 Method 1: 42-bit monotonic counter spanning `rand_a` (12
  /// bits) and the top 30 bits of `rand_b`, followed by a 32-bit random tail.
  Counter42
  /// RFC 9562 §6.2 Method 3: 12-bit binary fraction of the sub-millisecond
  /// nanosecond clock in `rand_a`, followed by a 30-bit monotonic counter and
  /// 32-bit random tail in `rand_b`.
  Frac12
}

///|
pub extend SubsecMode with Eq::{equal, not_equal}

///|
pub extend SubsecMode with Compare::{compare, lt, le, ge, gt}

///|
pub extend SubsecMode with Hash::{hash, hash_combine}

///|
pub extend SubsecMode with Debug::{to_repr}

///|
pub extend SubsecMode with ToJson::{to_json}

///|
pub extend SubsecMode with FromJson::{from_json}

///|
pub impl Show for SubsecMode with fn output(self, logger) {
  match self {
    Counter42 => logger.write_string("Counter42")
    Frac12 => logger.write_string("Frac12")
  }
}

///|
pub extend SubsecMode with Show::{output, to_string}

///|
/// Coarse error category separating caller input faults, unavailable entropy,
/// and generator capacity or clock-drift bounds.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum ErrorClass {
  /// Malformed text, invalid configuration parameter, or wrong byte length.
  InvalidInput
  /// Entropy source failed or ran dry.
  Unavailable
  /// Monotonic counter overflow or clock regression past tolerance.
  Exceeded
}

///|
pub extend ErrorClass with Eq::{equal, not_equal}

///|
pub extend ErrorClass with Compare::{compare, lt, le, ge, gt}

///|
pub extend ErrorClass with Hash::{hash, hash_combine}

///|
pub extend ErrorClass with Debug::{to_repr}

///|
pub extend ErrorClass with ToJson::{to_json}

///|
pub extend ErrorClass with FromJson::{from_json}

///|
pub impl Show for ErrorClass with fn output(self, logger) {
  match self {
    InvalidInput => logger.write_string("InvalidInput")
    Unavailable => logger.write_string("Unavailable")
    Exceeded => logger.write_string("Exceeded")
  }
}

///|
pub extend ErrorClass with Show::{output, to_string}

///|
/// Map a `Refused` error to its coarse `ErrorClass`.
pub fn Refused::error_class(self : Refused) -> ErrorClass {
  match self {
    Malformed(..) | Size(..) => InvalidInput
    Random(_) => Unavailable
    Exceeded(..) => Exceeded
  }
}

///|
/// Policy knobs for monotonic identifier generators, resolved through
/// `@moonknob.Merge` (`Preset < Config < Flat`).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct GenConfig {
  /// Backward clock drift handling policy.
  drift : DriftPolicy
  /// Sub-millisecond ordering layout for UUIDv7.
  subsec : SubsecMode
  /// When `true`, counter saturation raises `Refused::Exceeded` instead of
  /// advancing the emitted timestamp by one tick.
  strict_overflow : Bool
}

///|
pub extend GenConfig with Eq::{equal, not_equal}

///|
pub extend GenConfig with Debug::{to_repr}

///|
pub extend GenConfig with ToJson::{to_json}

///|
pub extend GenConfig with FromJson::{from_json}

///|
/// Default generator preset: `StepForward` on backward clock jumps, 42-bit
/// monotonic counter (`Counter42`), and timestamp advance on counter overflow.
pub let gen_config : GenConfig = {
  drift: StepForward,
  subsec: Counter42,
  strict_overflow: false,
}

///|
pub impl @moonknob.Mergeable for GenConfig with fn merge_into(
  self,
  extra,
  m,
  prefix,
) {
  {
    drift: m.pick(
      @moonknob.Merge::scoped_name(prefix, "drift"),
      self.drift,
      Some(extra.drift),
    ),
    subsec: m.pick(
      @moonknob.Merge::scoped_name(prefix, "subsec"),
      self.subsec,
      Some(extra.subsec),
    ),
    strict_overflow: m.pick(
      @moonknob.Merge::scoped_name(prefix, "strict_overflow"),
      self.strict_overflow,
      Some(extra.strict_overflow),
    ),
  }
}

///|
/// Resolve a base `GenConfig` against flat parameter overrides through
/// `@moonknob.Merge` (`Preset < Config < Flat`).
#callsite(autofill(loc))
pub fn GenConfig::resolve(
  config~ : GenConfig = gen_config,
  drift? : DriftPolicy,
  subsec? : SubsecMode,
  strict_overflow? : Bool,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[GenConfig] = Ignore,
  loc~ : SourceLoc,
) -> GenConfig {
  let m = @moonknob.Merge::new(wins)
  let merged : GenConfig = {
    drift: m.pick("drift", config.drift, drift),
    subsec: m.pick("subsec", config.subsec, subsec),
    strict_overflow: m.pick(
      "strict_overflow",
      config.strict_overflow,
      strict_overflow,
    ),
  }
  m.settle(clash, config, merged, "moonuuid: gen_config and arguments", loc~)
}
