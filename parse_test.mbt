///|
/// Parse an expression that must be valid, failing the test otherwise.
/// Shared with the other blackbox test files in this package.
fn must_parse(expr : String) -> @cron-mbt.CronSchedule raise {
  match @cron-mbt.CronSchedule::parse(expr) {
    Ok(schedule) => schedule
    Err(e) => fail("expected '\{expr}' to parse, got error: \{e.message()}")
  }
}

///|
test "valid expressions parse" {
  let valid = [
    "* * * * *", "0 9 * * 1-5", "*/15 * * * *", "0 0 29 2 *", "30 4 1,15 * 5", "0 0 * * 0",
    "0 0 * * 7", "0-30/5 * * * *", "5/20 * * * *", "0 0 1 1 0", "  0   9  *  *  1-5  ", // extra whitespace is fine
     "59 23 31 12 6",
  ]
  for expr in valid {
    ignore(must_parse(expr))
  }
}

///|
test "parsed schedule remembers its expression" {
  let schedule = must_parse("0 9 * * 1-5")
  assert_eq(schedule.expression(), "0 9 * * 1-5")
}

///|
test "invalid expressions are rejected with precise errors" {
  let cases : Array[(String, @cron-mbt.CronError)] = [
    ("", @cron-mbt.EmptyExpression),
    ("   ", @cron-mbt.EmptyExpression),
    ("* * * *", @cron-mbt.WrongFieldCount(4)),
    ("* * * * * *", @cron-mbt.WrongFieldCount(6)),
    (
      "61 * * * *",
      @cron-mbt.InvalidField(
        "minute", "value 61 is out of range (0-59) in \"61\"",
      ),
    ),
    (
      "* 24 * * *",
      @cron-mbt.InvalidField(
        "hour", "value 24 is out of range (0-23) in \"24\"",
      ),
    ),
    (
      "* * 0 * *",
      @cron-mbt.InvalidField(
        "day-of-month", "value 0 is out of range (1-31) in \"0\"",
      ),
    ),
    (
      "* * * 13 *",
      @cron-mbt.InvalidField(
        "month", "value 13 is out of range (1-12) in \"13\"",
      ),
    ),
    (
      "* * * * 8",
      @cron-mbt.InvalidField(
        "day-of-week", "value 8 is out of range (0-7) in \"8\"",
      ),
    ),
    (
      "a * * * *",
      @cron-mbt.InvalidField("minute", "invalid number \"a\" in \"a\""),
    ),
    (
      "5-2 * * * *",
      @cron-mbt.InvalidField(
        "minute", "range 5-2 in \"5-2\" starts after it ends",
      ),
    ),
    (
      "*/0 * * * *",
      @cron-mbt.InvalidField(
        "minute", "step must be a positive number in \"*/0\"",
      ),
    ),
    (
      "*/x * * * *",
      @cron-mbt.InvalidField("minute", "invalid number \"x\" in \"*/x\""),
    ),
    (
      "1,,2 * * * *",
      @cron-mbt.InvalidField(
        "minute", "empty item in \"1,,2\" (check for stray commas)",
      ),
    ),
    (
      "1/2/3 * * * *",
      @cron-mbt.InvalidField("minute", "too many '/' in \"1/2/3\""),
    ),
    ("-5 * * * *", @cron-mbt.InvalidField("minute", "missing number in \"-5\"")),
    (
      "1-2-3 * * * *",
      @cron-mbt.InvalidField("minute", "malformed range in \"1-2-3\""),
    ),
  ]
  for pair in cases {
    let (expr, expected) = pair
    match @cron-mbt.CronSchedule::parse(expr) {
      Err(e) => assert_eq(e, expected)
      Ok(_) => fail("expected '\{expr}' to be rejected")
    }
  }
}

///|
test "error messages are friendly" {
  assert_eq(@cron-mbt.EmptyExpression.message(), "cron expression is empty")
  assert_eq(
    @cron-mbt.WrongFieldCount(4).message(),
    "cron expression must have exactly 5 fields, but got 4",
  )
  match @cron-mbt.CronSchedule::parse("61 * * * *") {
    Err(e) =>
      assert_eq(
        e.message(),
        "minute field: value 61 is out of range (0-59) in \"61\"",
      )
    Ok(_) => fail("expected '61 * * * *' to be rejected")
  }
}

///|
test "month and weekday names parse" {
  let valid = [
    "0 0 1 JAN *", "0 0 29 FEB *", "0 9 * * MON-FRI", "0 0 * * SUN", "0 0 * * sun", // names are case-insensitive
     "0 0 * * Sun", "0 0 * JAN-MAR *", "0 0 * * MON,WED,FRI", "0 0 1 jan *", "0 0 * Dec *",
    "0 9 * * Mon-Fri", "0 0 * * MON-5", // a name and a number may mix in one range
  ]
  for expr in valid {
    ignore(must_parse(expr))
  }
}

///|
test "names mean the same as their numbers" {
  let named = must_parse("0 9 * * MON-FRI")
  let numeric = must_parse("0 9 * * 1-5")
  // Probe a full week at 09:00 (2024-01-01 was a Monday).
  for day in 1..<8 {
    let probe = @cron-mbt.DateTime::new(2024, 1, day, hour=9)
    assert_eq(named.matches(probe), numeric.matches(probe))
  }
  assert_true(named.matches(@cron-mbt.DateTime::new(2024, 1, 5, hour=9))) // Friday
  assert_false(named.matches(@cron-mbt.DateTime::new(2024, 1, 6, hour=9))) // Saturday
  let jan = must_parse("0 0 1 JAN *")
  assert_true(jan.matches(@cron-mbt.DateTime::new(2024, 1, 1)))
  assert_false(jan.matches(@cron-mbt.DateTime::new(2024, 2, 1)))
  let sunday = must_parse("0 12 * * SUN")
  assert_true(sunday.matches(@cron-mbt.DateTime::new(2024, 1, 7, hour=12)))
  assert_false(sunday.matches(@cron-mbt.DateTime::new(2024, 1, 8, hour=12)))
}

///|
test "question mark is an alias for star in the day fields" {
  for expr in ["0 0 ? * 5", "0 0 * * ?", "0 0 ? * ?", "0 0 ? * *"] {
    ignore(must_parse(expr))
  }
  // `?` in day-of-month leaves the weekday in charge, like `*` does.
  let fridays = must_parse("0 0 ? * 5")
  assert_true(fridays.matches(@cron-mbt.DateTime::new(2024, 4, 19))) // Friday
  assert_false(fridays.matches(@cron-mbt.DateTime::new(2024, 4, 15))) // Monday
  // `?` in day-of-week leaves the day-of-month in charge.
  let fifteenth = must_parse("0 0 15 * ?")
  assert_true(fifteenth.matches(@cron-mbt.DateTime::new(2024, 4, 15)))
  assert_false(fifteenth.matches(@cron-mbt.DateTime::new(2024, 4, 19)))
  // Both `?`: every day matches.
  let daily = must_parse("0 0 ? * ?")
  assert_true(daily.matches(@cron-mbt.DateTime::new(2024, 4, 19)))
  assert_true(daily.matches(@cron-mbt.DateTime::new(2024, 4, 15)))
}

///|
test "question mark is rejected outside the day fields" {
  let cases : Array[(String, @cron-mbt.CronError)] = [
    (
      "? * * * *",
      @cron-mbt.InvalidField("minute", "invalid number \"?\" in \"?\""),
    ),
    (
      "0 ? * * *",
      @cron-mbt.InvalidField("hour", "invalid number \"?\" in \"?\""),
    ),
    (
      "0 0 * ? *",
      @cron-mbt.InvalidField("month", "invalid number \"?\" in \"?\""),
    ),
  ]
  for pair in cases {
    let (expr, expected) = pair
    match @cron-mbt.CronSchedule::parse(expr) {
      Err(e) => assert_eq(e, expected)
      Ok(_) => fail("expected '\{expr}' to be rejected")
    }
  }
}

///|
test "names are rejected where they do not belong" {
  let cases : Array[(String, @cron-mbt.CronError)] = [
    (
      "JAN * * * *",
      @cron-mbt.InvalidField("minute", "invalid number \"JAN\" in \"JAN\""),
    ),
    (
      "0 0 * FOO *",
      @cron-mbt.InvalidField("month", "invalid number \"FOO\" in \"FOO\""),
    ),
    (
      "0 0 * * JAN",
      @cron-mbt.InvalidField("day-of-week", "invalid number \"JAN\" in \"JAN\""),
    ),
    (
      "0 0 * MON *",
      @cron-mbt.InvalidField("month", "invalid number \"MON\" in \"MON\""),
    ),
    (
      "0 0 * * FRI-MON",
      @cron-mbt.InvalidField(
        "day-of-week", "range 5-1 in \"FRI-MON\" starts after it ends",
      ),
    ),
  ]
  for pair in cases {
    let (expr, expected) = pair
    match @cron-mbt.CronSchedule::parse(expr) {
      Err(e) => assert_eq(e, expected)
      Ok(_) => fail("expected '\{expr}' to be rejected")
    }
  }
}
