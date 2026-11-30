///|
/// A civil date-time with minute precision.
///
/// MoonBit core has no calendar library, so cron-mbt carries its own small
/// date-time type plus the civil-date arithmetic it needs (leap years,
/// days-in-month, weekday derivation) implemented from scratch below.
///
/// Fields are public so values can be built with a struct literal, but
/// `DateTime::new` is the recommended constructor. A `DateTime` is expected
/// to be a *valid* calendar date-time (see `DateTime::is_valid`); values
/// produced by this library (e.g. from `CronSchedule::next`) always are.
#derive(Eq, Debug)
pub(all) struct DateTime {
  year : Int32
  month : Int32 // 1..12
  day : Int32 // 1..31, must exist in the given month
  hour : Int32 // 0..23
  minute : Int32 // 0..59
}

///|
/// Build a date-time. `hour` and `minute` default to 0 (midnight).
pub fn DateTime::new(
  year : Int32,
  month : Int32,
  day : Int32,
  hour~ : Int32 = 0,
  minute~ : Int32 = 0,
) -> DateTime {
  { year, month, day, hour, minute, }
}

///|
/// Gregorian leap-year rule: divisible by 4, except century years, which
/// must be divisible by 400.
pub fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
/// Number of days in `month` of `year`. Returns 0 for an invalid month.
pub fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Whether this value is a real calendar date-time: month in 1..12, day
/// exists in that month (so 2023-02-29 is invalid, 2024-02-29 is valid),
/// hour in 0..23 and minute in 0..59.
pub fn DateTime::is_valid(self : DateTime) -> Bool {
  self.month >= 1 &&
  self.month <= 12 &&
  self.day >= 1 &&
  self.day <= days_in_month(self.year, self.month) &&
  self.hour >= 0 &&
  self.hour <= 23 &&
  self.minute >= 0 &&
  self.minute <= 59
}

///|
/// Days from 1970-01-01 to the civil date `y`-`m`-`d` (negative before the
/// epoch). This is Howard Hinnant's well-known `days_from_civil` algorithm,
/// reimplemented here; it is exact for the whole proleptic Gregorian
/// calendar and needs no lookup tables.
fn days_from_civil(y0 : Int32, m : Int32, d : Int32) -> Int32 {
  let y = if m <= 2 { y0 - 1 } else { y0 }
  let era = (if y >= 0 { y } else { y - 399 }) / 400
  let yoe = y - era * 400 // year of era, [0, 399]
  let mp = if m > 2 { m - 3 } else { m + 9 } // month with March = 0
  let doy = (153 * mp + 2) / 5 + d - 1 // day of year, [0, 365]
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy // day of era, [0, 146096]
  era * 146097 + doe - 719468
}

///|
/// Inverse of `days_from_civil`: turn a day count relative to 1970-01-01
/// back into a `(year, month, day)` civil date. The result is always a
/// valid calendar date.
fn civil_from_days(z0 : Int32) -> (Int32, Int32, Int32) {
  let z = z0 + 719468
  let era = (if z >= 0 { z } else { z - 146096 }) / 146097
  let doe = z - era * 146097 // [0, 146096]
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365 // [0, 399]
  let y = yoe + era * 400
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100) // [0, 365]
  let mp = (5 * doy + 2) / 153 // month with March = 0, [0, 11]
  let d = doy - (153 * mp + 2) / 5 + 1 // [1, 31]
  let m = if mp < 10 { mp + 3 } else { mp - 9 } // [1, 12]
  let year = if m <= 2 { y + 1 } else { y }
  (year, m, d)
}

///|
/// Day of the week for this date: 0 = Sunday, 1 = Monday, ..., 6 = Saturday.
/// Derived from the day count: 1970-01-01 was a Thursday (4).
pub fn DateTime::weekday(self : DateTime) -> Int32 {
  let days = days_from_civil(self.year, self.month, self.day)
  ((days + 4) % 7 + 7) % 7
}

///|
/// This date as a day count relative to 1970-01-01.
fn DateTime::to_days(self : DateTime) -> Int32 {
  days_from_civil(self.year, self.month, self.day)
}

///|
/// Build a date-time from a day count relative to 1970-01-01 plus a
/// time of day. Always yields a valid calendar date.
fn datetime_from_days(days : Int32, hour : Int32, minute : Int32) -> DateTime {
  let (year, month, day) = civil_from_days(days)
  { year, month, day, hour, minute, }
}

///|
/// Shift by `n` minutes (this library only ever shifts forward, `n >= 0`),
/// rolling over hours, days, months and years as needed.
fn add_minutes(dt : DateTime, n : Int32) -> DateTime {
  let total = dt.hour * 60 + dt.minute + n
  let extra_days = total / 1440
  let within_day = total % 1440
  datetime_from_days(
    dt.to_days() + extra_days,
    within_day / 60,
    within_day % 60,
  )
}

///|
/// 00:00 on the day after `dt`'s date.
fn start_of_next_day(dt : DateTime) -> DateTime {
  datetime_from_days(dt.to_days() + 1, 0, 0)
}

///|
/// 00:00 on the first day of the month after `dt`'s month.
fn start_of_next_month(dt : DateTime) -> DateTime {
  if dt.month == 12 {
    { year: dt.year + 1, month: 1, day: 1, hour: 0, minute: 0, }
  } else {
    { year: dt.year, month: dt.month + 1, day: 1, hour: 0, minute: 0, }
  }
}

///|
fn pad2(n : Int32) -> String {
  if n >= 0 && n < 10 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn pad4(n : Int32) -> String {
  if n >= 0 && n < 10 {
    "000\{n}"
  } else if n >= 10 && n < 100 {
    "00\{n}"
  } else if n >= 100 && n < 1000 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
/// Format as `YYYY-MM-DD HH:MM`, e.g. `2024-02-29 09:05`.
pub fn DateTime::to_string(self : DateTime) -> String {
  "\{pad4(self.year)}-\{pad2(self.month)}-\{pad2(self.day)} \{pad2(self.hour)}:\{pad2(self.minute)}"
}
