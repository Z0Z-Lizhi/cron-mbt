# Using cron-mbt

A short guide with worked examples. Everything below uses the public
API of the root package, imported under the alias `@cron-mbt`.

## 1. Parse an expression

```moonbit
match @cron-mbt.CronSchedule::parse("0 9 * * 1-5") {
  Ok(schedule) => println("parsed: \{schedule.expression()}")
  Err(e) => println("error: \{e.message()}")
}
```

An expression has exactly five fields —
`minute hour day-of-month month day-of-week` — and each field is a
comma-separated list of items: `*`, a single value, or a range
`a-b`, each optionally followed by `/step`.

The examples below use this shorthand for "parse, or fail loudly"
— an ordinary helper in your own code, not part of the library:

```moonbit
fn parse_ok(expr : String) -> @cron-mbt.CronSchedule raise {
  match @cron-mbt.CronSchedule::parse(expr) {
    Ok(schedule) => schedule
    Err(e) => fail(e.message())
  }
}
```

## 2. Validation errors tell you what is wrong

Parsing never panics; it returns a `CronError` whose `message()`
names the field and the offending text:

```moonbit
@cron-mbt.CronSchedule::parse("0 25 * * *")
// Err: hour field: value 25 is out of range (0-23) in "25"

@cron-mbt.CronSchedule::parse("* * *")
// Err: cron expression must have exactly 5 fields, but got 3

@cron-mbt.CronSchedule::parse("*/0 * * * *")
// Err: minute field: step must be a positive number in "*/0"
```

The three error shapes are `EmptyExpression`, `WrongFieldCount(n)`
and `InvalidField(field, detail)`, so callers can also match on them
programmatically instead of printing the message.

## 3. Test whether a moment matches

Build a `DateTime` and call `matches`:

```moonbit
let schedule = parse_ok("0 9 * * 1-5") // 09:00, Monday to Friday
schedule.matches(@cron-mbt.DateTime::new(2024, 1, 1, hour=9)) // true (Monday)
schedule.matches(@cron-mbt.DateTime::new(2024, 1, 6, hour=9)) // false (Saturday)
```

Day-of-month / day-of-week follow the standard cron rule: when
**both** day fields are restricted, a day matches if **either**
does — `0 0 15 * 5` fires on the 15th of every month *and* on every
Friday. When one of them is `*` (or `?`), the other alone decides.

## 4. Compute the next run

`next(from)` returns the first run **strictly after** `from`:

```moonbit
let schedule = parse_ok("0 9 * * 1-5")
schedule.next(@cron-mbt.DateTime::new(2024, 1, 5, hour=10))
// Some(2024-01-08 09:00) — Friday 10:00 -> Monday 09:00
```

An expression that can never fire returns `None` instead of
looping forever:

```moonbit
parse_ok("0 0 30 2 *").next(@cron-mbt.DateTime::new(2024, 1, 1))
// None — February 30th does not exist
```

## 5. Collect several runs with `next_n`

```moonbit
let daily = parse_ok("30 8 * * *")
daily.next_n(@cron-mbt.DateTime::new(2024, 2, 27, hour=12), 3)
// [2024-02-28 08:30, 2024-02-29 08:30, 2024-03-01 08:30]
```

The result is shorter than requested when the schedule stops
firing, and empty when `n` is not positive.

## 6. Names and `?`

Month and weekday names work anywhere a number may appear, in any
case, including ranges, lists and steps:

```moonbit
parse_ok("0 9 ? JAN-MAR MON-FRI") // 09:00 on weekdays, Jan–Mar
parse_ok("0 0 29 FEB *")          // leap day
parse_ok("0 12 * * SUN,SAT")      // weekend lunchtimes
```

`?` means "no specific value" in the day-of-month and day-of-week
fields and behaves exactly like `*` there — handy when the other
day field carries the restriction, as in the first example above.

## 7. The `DateTime` type

cron-mbt carries its own minute-precision date-time (MoonBit core
has no calendar library):

```moonbit
let dt = @cron-mbt.DateTime::new(2024, 2, 29, hour=9, minute=5)
dt.is_valid()   // true  (2024 is a leap year)
dt.weekday()    // 4     (Thursday; 0 = Sunday .. 6 = Saturday)
dt.to_string()  // "2024-02-29 09:05"

@cron-mbt.is_leap_year(2100)          // false (century rule)
@cron-mbt.days_in_month(2024, 2)      // 29
```

Values returned by `next` / `next_n` are always valid date-times.

## 8. Putting it together: a tiny scheduler loop

cron-mbt is pure logic — it computes times, your runtime sleeps
and acts:

```moonbit
pub fn run_every(from : @cron-mbt.DateTime) -> Unit {
  let schedule = parse_ok("*/15 * * * *")
  for t in schedule.next_n(from, 4) {
    println("next runs: \{t.to_string()}")
  }
}
```
