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
