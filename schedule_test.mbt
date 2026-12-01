///|
/// Shorthand for building a date-time in tests.
fn dt(
  year : Int32,
  month : Int32,
  day : Int32,
  hour~ : Int32 = 0,
  minute~ : Int32 = 0,
) -> @cron-mbt.DateTime {
  @cron-mbt.DateTime::new(year, month, day, hour~, minute~)
}

///|
/// Compute the next run of an expression that must have one.
fn must_next(
  expr : String,
  from : @cron-mbt.DateTime,
) -> @cron-mbt.DateTime raise {
  match must_parse(expr).next(from) {
    Some(t) => t
    None =>
      fail("expected '\{expr}' to have a next time after \{from.to_string()}")
  }
}

///|
test "matches: weekday working-hours schedule" {
  let schedule = must_parse("0 9 * * 1-5")
  assert_true(schedule.matches(dt(2024, 1, 1, hour=9))) // Monday 09:00
  assert_true(schedule.matches(dt(2024, 1, 5, hour=9))) // Friday 09:00
  assert_false(schedule.matches(dt(2024, 1, 6, hour=9))) // Saturday
  assert_false(schedule.matches(dt(2024, 1, 7, hour=9))) // Sunday
  assert_false(schedule.matches(dt(2024, 1, 1, hour=9, minute=1)))
  assert_false(schedule.matches(dt(2024, 1, 1, hour=10)))
}

///|
test "matches: steps, ranges and lists" {
  let steps = must_parse("*/20 * * * *")
  assert_true(steps.matches(dt(2024, 1, 1, minute=0)))
  assert_true(steps.matches(dt(2024, 1, 1, minute=20)))
  assert_true(steps.matches(dt(2024, 1, 1, minute=40)))
  assert_false(steps.matches(dt(2024, 1, 1, minute=10)))
  let ranged = must_parse("0-30/10 * * * *")
  assert_true(ranged.matches(dt(2024, 1, 1, minute=30)))
  assert_false(ranged.matches(dt(2024, 1, 1, minute=40)))
  let listed = must_parse("0 0 1,15 * *")
  assert_true(listed.matches(dt(2024, 3, 1)))
  assert_true(listed.matches(dt(2024, 3, 15)))
  assert_false(listed.matches(dt(2024, 3, 16)))
  let monthly = must_parse("0 0 1 6 *")
  assert_true(monthly.matches(dt(2024, 6, 1)))
  assert_false(monthly.matches(dt(2024, 7, 1)))
}

///|
test "matches: day-of-month / day-of-week OR semantics" {
  // Both restricted: a day matches if EITHER the 15th OR a Friday.
  let either = must_parse("0 0 15 * 5")
  assert_true(either.matches(dt(2024, 3, 15))) // Friday the 15th (both)
  assert_true(either.matches(dt(2024, 4, 15))) // Monday the 15th (DOM only)
  assert_true(either.matches(dt(2024, 4, 19))) // Friday the 19th (DOW only)
  assert_false(either.matches(dt(2024, 4, 16))) // Tuesday the 16th (neither)
  // Only day-of-month restricted: weekday is irrelevant.
  let dom_only = must_parse("0 0 15 * *")
  assert_true(dom_only.matches(dt(2024, 4, 15)))
  assert_false(dom_only.matches(dt(2024, 4, 19))) // a Friday, but not the 15th
  // Only day-of-week restricted: date is irrelevant.
  let dow_only = must_parse("0 0 * * 5")
  assert_true(dow_only.matches(dt(2024, 4, 19))) // Friday
  assert_false(dow_only.matches(dt(2024, 4, 15))) // the 15th, but a Monday
}

///|
test "matches: Sunday is both 0 and 7" {
  let sunday = dt(2024, 1, 7, hour=12) // 2024-01-07 was a Sunday
  let monday = dt(2024, 1, 8, hour=12)
  assert_true(must_parse("0 12 * * 0").matches(sunday))
  assert_true(must_parse("0 12 * * 7").matches(sunday))
  assert_false(must_parse("0 12 * * 0").matches(monday))
  assert_false(must_parse("0 12 * * 7").matches(monday))
}

///|
test "next: same day, later time" {
  assert_eq(
    must_next("30 9 * * *", dt(2024, 1, 1, hour=9)),
    dt(2024, 1, 1, hour=9, minute=30),
  )
  assert_eq(must_next("* * * * *", dt(2024, 1, 1)), dt(2024, 1, 1, minute=1))
  assert_eq(
    must_next("*/15 * * * *", dt(2024, 1, 1, hour=10, minute=7)),
    dt(2024, 1, 1, hour=10, minute=15),
  )
}

///|
test "next: strictly after the start time" {
  // 09:00 itself matches, but next must be the following day's run.
  assert_eq(
    must_next("0 9 * * *", dt(2024, 1, 1, hour=9)),
    dt(2024, 1, 2, hour=9),
  )
  assert_eq(
    must_next("*/15 * * * *", dt(2024, 1, 1, hour=10, minute=15)),
    dt(2024, 1, 1, hour=10, minute=30),
  )
}

///|
test "next: day, month and year rollover" {
  assert_eq(
    must_next("0 9 * * *", dt(2024, 1, 1, hour=10)),
    dt(2024, 1, 2, hour=9),
  )
  assert_eq(must_next("0 0 1 * *", dt(2024, 1, 15, hour=12)), dt(2024, 2, 1))
  assert_eq(must_next("0 0 1 1 *", dt(2024, 6, 1)), dt(2025, 1, 1))
  assert_eq(
    must_next("0 0 * * 1", dt(2024, 1, 5, hour=10)), // Friday -> Monday
    dt(2024, 1, 8),
  )
  assert_eq(
    must_next("0 12 * * 7", dt(2024, 1, 6, hour=13)), // Saturday -> Sunday
    dt(2024, 1, 7, hour=12),
  )
}

///|
test "next: leap day schedules" {
  assert_eq(must_next("0 0 29 2 *", dt(2023, 3, 1)), dt(2024, 2, 29))
  assert_eq(must_next("0 0 29 2 *", dt(2024, 2, 29)), dt(2028, 2, 29))
}

///|
test "next: stepping a daily schedule across a leap February" {
  let schedule = must_parse("15 8 * * *")
  let mut t = dt(2024, 2, 27, hour=12)
  let expected = [
    dt(2024, 2, 28, hour=8, minute=15),
    dt(2024, 2, 29, hour=8, minute=15),
    dt(2024, 3, 1, hour=8, minute=15),
    dt(2024, 3, 2, hour=8, minute=15),
  ]
  for want in expected {
    match schedule.next(t) {
      Some(got) => {
        assert_eq(got, want)
        assert_true(schedule.matches(got))
        t = got
      }
      None => fail("daily schedule unexpectedly had no next time")
    }
  }
}

///|
test "next: impossible dates have no next time" {
  // February 30th and 31st never occur.
  assert_true(must_parse("0 0 30 2 *").next(dt(2024, 1, 1)) is None)
  assert_true(must_parse("0 0 31 2 *").next(dt(2024, 1, 1)) is None)
  // April has only 30 days.
  assert_true(must_parse("0 0 31 4 *").next(dt(2024, 1, 1)) is None)
}

///|
test "next_n collects consecutive run times" {
  // Across the 2024 leap day, at 08:30 every day.
  let daily = must_parse("30 8 * * *")
  assert_eq(daily.next_n(dt(2024, 2, 27, hour=12), 4), [
    dt(2024, 2, 28, hour=8, minute=30),
    dt(2024, 2, 29, hour=8, minute=30),
    dt(2024, 3, 1, hour=8, minute=30),
    dt(2024, 3, 2, hour=8, minute=30),
  ])
  // Leap-day schedules four years apart.
  let leap = must_parse("0 0 29 2 *")
  assert_eq(leap.next_n(dt(2023, 1, 1), 2), [dt(2024, 2, 29), dt(2028, 2, 29)])
  // Asking for zero runs, and a schedule that can never fire.
  assert_eq(daily.next_n(dt(2024, 1, 1), 0), [])
  assert_eq(must_parse("0 0 30 2 *").next_n(dt(2024, 1, 1), 3), [])
}

///|
test "next: leap day 2028" {
  // 2028 is a leap year; from the day before, and from a year before.
  assert_eq(must_next("0 0 29 2 *", dt(2028, 2, 28)), dt(2028, 2, 29))
  assert_eq(must_next("0 0 29 2 *", dt(2027, 3, 1)), dt(2028, 2, 29))
  // One minute before the leap-day run still lands on it.
  assert_eq(
    must_next("30 23 28 2 *", dt(2028, 2, 28, hour=23, minute=29)),
    dt(2028, 2, 28, hour=23, minute=30),
  )
  assert_eq(
    must_next("0 0 29 2 *", dt(2028, 2, 28, hour=23, minute=59)),
    dt(2028, 2, 29),
  )
}

///|
test "next: month-end rollover skips months without a 31st" {
  // April has 30 days, so the 31st schedule jumps April -> May.
  assert_eq(must_next("0 0 31 * *", dt(2024, 4, 30)), dt(2024, 5, 31))
  // Strictly after Jan 31 00:00, February (29 days in 2024) is skipped too.
  assert_eq(must_next("0 0 31 * *", dt(2024, 1, 31)), dt(2024, 3, 31))
  // The 30th exists in every month except February.
  assert_eq(must_next("0 0 30 * *", dt(2024, 1, 30)), dt(2024, 3, 30))
}

///|
test "next: year rollover" {
  // A daily schedule steps over New Year like any other day.
  assert_eq(must_next("0 0 * * *", dt(2024, 12, 31)), dt(2025, 1, 1))
  // Even at minute precision, the last minute of the year rolls over.
  assert_eq(
    must_next("* * * * *", dt(2024, 12, 31, hour=23, minute=59)),
    dt(2025, 1, 1),
  )
  // A New Year's Day schedule fires again a full year later.
  assert_eq(
    must_next("0 0 1 1 *", dt(2024, 12, 31, hour=23, minute=59)),
    dt(2025, 1, 1),
  )
  assert_eq(
    must_next("59 23 31 12 *", dt(2024, 12, 31, hour=23, minute=59)),
    dt(2025, 12, 31, hour=23, minute=59),
  )
}
