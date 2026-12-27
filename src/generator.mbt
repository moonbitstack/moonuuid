///|
/// Identifiers from a clock and a source of random bytes the caller
/// supplies, keeping what the time-based versions need between calls:
/// version 1 and 6 timestamps never repeat or go back, and version 7 ids
/// made within one millisecond count up, so they sort in the order made.
struct Generator {
  clock : () -> Int64
  random : &@moonseed.Source
  config : GenConfig
  mut last_ticks : Int64?
  mut last_ticks_v6 : Int64?
  mut last_millis : Int64?
  mut last_nanos : Int64?
  mut last_counter : UInt64
}

///|
/// `clock` gives nanoseconds since 1970; `random` is where the random bits
/// come from: `@system.source` from `moonseed/system` in a program, or a
/// `Replay` of fixed bytes in a test that wants the same ids every run.
///
/// Optional `config` and flat `drift`/`subsec`/`strict_overflow` knobs merge
/// through `@moonknob.Merge` (`Preset < Config < Flat`).
#callsite(autofill(loc))
pub fn Generator::new(
  clock~ : () -> Int64,
  random~ : &@moonseed.Source,
  config~ : GenConfig = gen_config,
  drift? : DriftPolicy,
  subsec? : SubsecMode,
  strict_overflow? : Bool,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[GenConfig] = Ignore,
  loc~ : SourceLoc,
) -> Generator {
  let resolved = GenConfig::resolve(
    config~,
    drift?,
    subsec?,
    strict_overflow?,
    wins~,
    clash~,
    loc~,
  )
  {
    clock,
    random,
    config: resolved,
    last_ticks: None,
    last_ticks_v6: None,
    last_millis: None,
    last_nanos: None,
    last_counter: 0UL,
  }
}

///|
/// Effective generator configuration after `@moonknob.Merge` resolution.
pub fn Generator::config(self : Generator) -> GenConfig {
  self.config
}

///|
fn Generator::bytes(self : Generator, n : Int32) -> Bytes raise Refused {
  @moonseed.bytes(n, self.random) catch {
    why => raise Random(why)
  }
}

///|
/// A 14-bit clock sequence from the random source.
fn Generator::clock_seq(self : Generator) -> Int32 raise Refused {
  let b = self.bytes(2)
  ((b[0].to_int() << 8) | b[1].to_int()) & 0x3FFF
}

///|
fn next_ticks(now : Int64, last : Int64?) -> Int64 {
  let t = ticks_of(now)
  match last {
    Some(prev) if t <= prev => prev + 1L
    _ => t
  }
}

///|
fn read_tail32(b : Bytes) -> UInt64 {
  (b[0].to_uint64() << 24) |
  (b[1].to_uint64() << 16) |
  (b[2].to_uint64() << 8) |
  b[3].to_uint64()
}

///|
fn split_nanos(now : Int64) -> (Int64, Int64) {
  let rem = now % 1_000_000L
  if rem < 0L {
    (now / 1_000_000L - 1L, rem + 1_000_000L)
  } else {
    (now / 1_000_000L, rem)
  }
}

///|
fn Generator::check_refuse_drift(
  self : Generator,
  now : Int64,
) -> Unit raise Refused {
  match (self.config.drift, self.last_nanos) {
    (Refuse(max_drift_ns), Some(prev_ns)) if now < prev_ns => {
      let drift_ns = prev_ns - now
      if drift_ns > max_drift_ns {
        raise Exceeded(
          reason="clock drifted back by \{drift_ns}ns (limit \{max_drift_ns}ns)",
        )
      }
    }
    _ => ()
  }
}

///|
fn Generator::record_nanos(self : Generator, now : Int64) -> Unit {
  match self.last_nanos {
    Some(prev) if now <= prev => ()
    _ => self.last_nanos = Some(now)
  }
}

///|
/// Version 1 with `node`; the clock sequence is random unless given.
pub fn Generator::v1(
  self : Generator,
  node~ : Int64,
  clock_seq? : Int32,
) -> Uuid raise Refused {
  let now = (self.clock)()
  self.check_refuse_drift(now)
  let ticks = next_ticks(now, self.last_ticks)
  self.last_ticks = Some(ticks)
  self.record_nanos(now)
  let clock_seq = match clock_seq {
    Some(c) => c
    None => self.clock_seq()
  }
  v1(ticks~, clock_seq~, node~)
}

///|
/// Version 6 with `node`; the clock sequence is random unless given.
pub fn Generator::v6(
  self : Generator,
  node~ : Int64,
  clock_seq? : Int32,
) -> Uuid raise Refused {
  let now = (self.clock)()
  self.check_refuse_drift(now)
  let ticks = next_ticks(now, self.last_ticks_v6)
  self.last_ticks_v6 = Some(ticks)
  self.record_nanos(now)
  let clock_seq = match clock_seq {
    Some(c) => c
    None => self.clock_seq()
  }
  v6(ticks~, clock_seq~, node~)
}

///|
/// Version 4 from 16 random bytes.
pub fn Generator::v4(self : Generator) -> Uuid raise Refused {
  v4(self.bytes(16))
}

///|
fn Generator::frac_seed(
  self : Generator,
  frac12 : UInt64,
) -> (UInt64, UInt64) raise Refused {
  let b = self.bytes(8)
  let seq_raw = (b[0].to_uint64() << 24) |
    (b[1].to_uint64() << 16) |
    (b[2].to_uint64() << 8) |
    b[3].to_uint64()
  let seq30 = seq_raw & 0x1FFFFFFFUL
  let tail = (b[4].to_uint64() << 24) |
    (b[5].to_uint64() << 16) |
    (b[6].to_uint64() << 8) |
    b[7].to_uint64()
  (((frac12 & 0xFFFUL) << 30) | seq30, tail)
}

///|
/// Version 7. Within one millisecond the counter goes up by one with a
/// fresh random tail; when the clock steps back, the millisecond after the
/// last one is used; when the counter runs out, the millisecond moves on.
///
/// Honors `GenConfig.drift` (`StepForward`, `BorrowCounter`, `Refuse`),
/// `GenConfig.subsec` (`Counter42` or RFC 9562 §6.2 Method 3 `Frac12`), and
/// `GenConfig.strict_overflow`.
pub fn Generator::v7(self : Generator) -> Uuid raise Refused {
  let now = (self.clock)()
  self.check_refuse_drift(now)
  let (raw_ms, sub_ns) = split_nanos(now)
  let mut millis = raw_ms
  let (counter, tail) = match self.config.subsec {
    Counter42 =>
      match self.last_millis {
        Some(prev) if millis <= prev => {
          if millis < prev {
            match self.config.drift {
              StepForward => millis = prev + 1L
              BorrowCounter | Refuse(_) => millis = prev
            }
          }
          let counter = self.last_counter + 1UL
          if counter > 0x3FFFFFFFFFFUL {
            if self.config.strict_overflow {
              raise Exceeded(reason="v7 42-bit counter overflow")
            }
            millis += 1L
            counter_and_tail(self.bytes(10))
          } else {
            (counter, read_tail32(self.bytes(4)))
          }
        }
        _ => counter_and_tail(self.bytes(10))
      }
    Frac12 => {
      let frac12 = (sub_ns * 4096L / 1_000_000L).reinterpret_as_uint64() &
        0xFFFUL
      let prev_frac = (self.last_counter >> 30) & 0xFFFUL
      match self.last_millis {
        Some(prev) if millis < prev =>
          match self.config.drift {
            StepForward => {
              let stepped = prev + 1L
              millis = stepped
              self.frac_seed(0UL)
            }
            BorrowCounter | Refuse(_) => {
              millis = prev
              let next_ctr = self.last_counter + 1UL
              if next_ctr > 0x3FFFFFFFFFFUL {
                if self.config.strict_overflow {
                  raise Exceeded(reason="v7 sub-millisecond counter overflow")
                }
                millis += 1L
                self.frac_seed(0UL)
              } else {
                (next_ctr, read_tail32(self.bytes(4)))
              }
            }
          }
        Some(prev) if millis == prev && frac12 <= prev_frac => {
          let next_ctr = self.last_counter + 1UL
          if next_ctr > 0x3FFFFFFFFFFUL {
            if self.config.strict_overflow {
              raise Exceeded(reason="v7 sub-millisecond counter overflow")
            }
            millis += 1L
            self.frac_seed(0UL)
          } else {
            (next_ctr, read_tail32(self.bytes(4)))
          }
        }
        _ => self.frac_seed(frac12)
      }
    }
  }
  self.last_millis = Some(millis)
  self.last_counter = counter
  self.record_nanos(now)
  seven(millis.reinterpret_as_uint64(), counter, tail)
}

///|
/// Generate `count` strictly monotonic UUIDv7 identifiers in a batch.
pub fn Generator::v7_batch(
  self : Generator,
  count : Int32,
) -> Array[Uuid] raise Refused {
  if count < 0 {
    raise Size(want=0, got=count)
  }
  let out : Array[Uuid] = Array(capacity=count)
  for _ in 0..<count {
    out.push(self.v7())
  }
  out
}
