///|
test "leap year rules" {
  assert_true(@cron-mbt.is_leap_year(2000)) // divisible by 400
  assert_false(@cron-mbt.is_leap_year(1900)) // century, not by 400
  assert_false(@cron-mbt.is_leap_year(2100)) // century, not by 400
  assert_true(@cron-mbt.is_leap_year(2024))
  assert_false(@cron-mbt.is_leap_year(2023))
}

///|
test "days in month" {
  assert_eq(@cron-mbt.days_in_month(2024, 1), 31)
  assert_eq(@cron-mbt.days_in_month(2024, 2), 29) // leap year
  assert_eq(@cron-mbt.days_in_month(2023, 2), 28)
  assert_eq(@cron-mbt.days_in_month(2000, 2), 29)
  assert_eq(@cron-mbt.days_in_month(1900, 2), 28)
  assert_eq(@cron-mbt.days_in_month(2024, 4), 30)
  assert_eq(@cron-mbt.days_in_month(2024, 12), 31)
  assert_eq(@cron-mbt.days_in_month(2024, 13), 0) // invalid month
}

///|
test "datetime validity" {
  assert_true(@cron-mbt.DateTime::new(2024, 2, 29).is_valid())
  assert_false(@cron-mbt.DateTime::new(2023, 2, 29).is_valid())
  assert_false(@cron-mbt.DateTime::new(2024, 13, 1).is_valid())
  assert_false(@cron-mbt.DateTime::new(2024, 0, 1).is_valid())
  assert_false(@cron-mbt.DateTime::new(2024, 4, 31).is_valid())
  assert_false(@cron-mbt.DateTime::new(2024, 1, 1, hour=24).is_valid())
  assert_false(@cron-mbt.DateTime::new(2024, 1, 1, minute=60).is_valid())
  assert_true(
    @cron-mbt.DateTime::new(2024, 1, 1, hour=23, minute=59).is_valid(),
  )
}

///|
test "weekday of known dates" {
  // 0 = Sunday, 1 = Monday, ..., 6 = Saturday.
  assert_eq(@cron-mbt.DateTime::new(1970, 1, 1).weekday(), 4) // Thursday
  assert_eq(@cron-mbt.DateTime::new(2000, 1, 1).weekday(), 6) // Saturday
  assert_eq(@cron-mbt.DateTime::new(2023, 12, 31).weekday(), 0) // Sunday
  assert_eq(@cron-mbt.DateTime::new(2024, 1, 1).weekday(), 1) // Monday
  assert_eq(@cron-mbt.DateTime::new(2024, 1, 7).weekday(), 0) // Sunday
  assert_eq(@cron-mbt.DateTime::new(2024, 2, 29).weekday(), 4) // Thursday
  assert_eq(@cron-mbt.DateTime::new(2024, 4, 19).weekday(), 5) // Friday
}

///|
test "datetime to_string" {
  assert_eq(
    @cron-mbt.DateTime::new(2024, 2, 29, hour=9, minute=5).to_string(),
    "2024-02-29 09:05",
  )
  assert_eq(
    @cron-mbt.DateTime::new(2025, 12, 31, hour=23, minute=59).to_string(),
    "2025-12-31 23:59",
  )
  assert_eq(@cron-mbt.DateTime::new(2024, 1, 1).to_string(), "2024-01-01 00:00")
}
