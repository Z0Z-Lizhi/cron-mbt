///|
/// A parsed cron expression: for each field, the set of values it accepts.
///
/// Build one with `CronSchedule::parse`. The day-of-month / day-of-week
/// interaction follows standard cron semantics (see `matches`).
pub struct CronSchedule {
  minutes : Array[Bool] // index 0..59
  hours : Array[Bool] // index 0..23
  dom : Array[Bool] // index 1..31 (slot 0 unused)
  months : Array[Bool] // index 1..12 (slot 0 unused)
  dow : Array[Bool] // index 0..6, 0 = Sunday
  dom_star : Bool // day-of-month field was written as a star field
  dow_star : Bool // day-of-week field was written as a star field
  expr : String // the original expression text
}

///|
/// The original expression this schedule was parsed from.
pub fn CronSchedule::expression(self : CronSchedule) -> String {
  self.expr
}

///|
/// Whether the *day* of `dt` satisfies the day-of-month and day-of-week
/// fields, under standard cron semantics:
///
/// - if both fields are restricted (neither is a star field), the day
///   matches when **either** field matches (the classic cron OR rule);
/// - if exactly one is a star field, the other field alone decides;
/// - if both are star fields, every day matches.
fn CronSchedule::day_matches(self : CronSchedule, dt : DateTime) -> Bool {
  if self.dom_star && self.dow_star {
    true
  } else if self.dom_star {
    self.dow[dt.weekday()]
  } else if self.dow_star {
    self.dom[dt.day]
  } else {
    self.dom[dt.day] || self.dow[dt.weekday()]
  }
}

///|
/// Whether `dt` matches this schedule: minute, hour and month must be in
/// their fields' value sets, and the day must satisfy the day-of-month /
/// day-of-week rule described on the type.
pub fn CronSchedule::matches(self : CronSchedule, dt : DateTime) -> Bool {
  self.minutes[dt.minute] &&
  self.hours[dt.hour] &&
  self.months[dt.month] &&
  self.day_matches(dt)
}

///|
/// The first date-time **strictly after** `from` that matches this
/// schedule, or `None` if there is none within the search bound.
///
/// The search advances field-wise (skipping whole months, days or hours
/// that cannot match) rather than minute by minute, and gives up after
/// roughly 8 years. Eight years covers the longest gap any satisfiable
/// 5-field expression can have — Feb 29 across a non-leap century year
/// (2096 -> 2104) — so `None` means the expression can never fire at all,
/// e.g. `0 0 30 2 *` (February 30th does not exist).
pub fn CronSchedule::next(self : CronSchedule, from : DateTime) -> DateTime? {
  let limit = from.to_days() + 366 * 8 + 2
  let mut cur = add_minutes(from, 1)
  while cur.to_days() <= limit {
    if !self.months[cur.month] {
      cur = start_of_next_month(cur)
    } else if !self.day_matches(cur) {
      cur = start_of_next_day(cur)
    } else if !self.hours[cur.hour] {
      cur = add_minutes(cur, 60 - cur.minute)
    } else if !self.minutes[cur.minute] {
      cur = add_minutes(cur, 1)
    } else {
      return Some(cur)
    }
  }
  None
}

///|
/// The next `n` run times strictly after `from`, in chronological order.
///
/// This is a convenience wrapper around repeated calls to `next`: the
/// result holds up to `n` entries and is shorter (possibly empty) when
/// the schedule stops firing — either because `next` found no further
/// run time, or because `n` is not positive.
pub fn CronSchedule::next_n(
  self : CronSchedule,
  from : DateTime,
  n : Int32,
) -> Array[DateTime] {
  let out : Array[DateTime] = []
  let mut cursor = from
  while out.length() < n {
    match self.next(cursor) {
      Some(t) => {
        out.push(t)
        cursor = t
      }
      None => break
    }
  }
  out
}
