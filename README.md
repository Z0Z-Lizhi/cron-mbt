# cron-mbt

用 MoonBit 原生实现 Cron 表达式的解析、校验与下一次执行时间计算，为 MoonBit 生态补上定时任务调度所需的基础库。

A MoonBit-native cron expression library: parse and validate standard
5-field cron expressions, test whether a date-time matches, and compute
the next run time. Pure logic, no external dependencies — including its
own civil-date arithmetic (leap years, days-in-month, weekdays), since
MoonBit core has no calendar library.

## Features

- **Parse** standard 5-field cron expressions
  (`minute hour day-of-month month day-of-week`)
- **Full syntax** per field: `*` (any), `,` (list), `-` (range),
  `/` (step) — e.g. `*/15`, `1-5`, `1,15`, `0-30/5`, `5/20`
- **Validation with friendly errors**: out-of-range values, malformed
  ranges, bad steps, wrong field counts and empty expressions are all
  reported with the field name and the offending text
- **Matching**: decide whether a date-time matches an expression, with
  standard cron day-of-month / day-of-week semantics (see below)
- **Next run time**: field-wise search (skips whole months/days/hours
  that cannot match); returns `None` for expressions that can never
  fire, such as February 30th. `next_n` collects several upcoming
  runs in one call
- **Day-of-week**: both `0` and `7` mean Sunday
- **Month and weekday names**: `JAN`-`DEC` and `SUN`-`SAT`,
  case-insensitive, anywhere a number may appear —
  e.g. `0 9 * JAN-MAR MON-FRI`
- **`?` in the day fields**: Quartz-style alias for `*`
  ("no specific value"), e.g. `0 0 ? * 5`
- A small self-contained `DateTime` type (minute precision) with
  validity checking, weekday derivation and `YYYY-MM-DD HH:MM`
  formatting

## Usage

Add the module as a dependency of your MoonBit package and import it;
the package alias is `@cron-mbt`.

### Parse, match, and find the next run

```moonbit
pub fn demo() -> Unit {
  match @cron-mbt.CronSchedule::parse("0 9 * * 1-5") {
    Err(e) => println("parse failed: \{e.message()}")
    Ok(schedule) => {
      let friday_10am = @cron-mbt.DateTime::new(2024, 1, 5, hour=10)
      // Friday 10:00 does not match a 09:00 schedule:
      println("\{schedule.matches(friday_10am)}") // false
      // The next run after Friday 10:00 is Monday at 09:00:
      match schedule.next(friday_10am) {
        Some(t) => println(t.to_string()) // 2024-01-08 09:00
        None => println("no next run")
      }
    }
  }
}
```

### Errors explain exactly what is wrong

```moonbit
match @cron-mbt.CronSchedule::parse("61 * * * *") {
  Err(e) => println(e.message())
  // prints: minute field: value 61 is out of range (0-59) in "61"
  Ok(_) => ()
}
```

`CronSchedule::parse` returns `Result[CronSchedule, CronError]`, where
`CronError` is one of `EmptyExpression`, `WrongFieldCount(n)` or
`InvalidField(field, detail)`.

### Names, `?`, and several runs at once

```moonbit
pub fn demo_names() -> Unit {
  match @cron-mbt.CronSchedule::parse("0 9 ? JAN-MAR MON-FRI") {
    Err(e) => println("parse failed: \{e.message()}")
    Ok(s) => {
      let runs = s.next_n(@cron-mbt.DateTime::new(2024, 1, 1), 3)
      for t in runs {
        println(t.to_string())
      }
      // 2024-01-01 09:00
      // 2024-01-02 09:00
      // 2024-01-03 09:00
    }
  }
}
```

### The `DateTime` type

```moonbit
let dt = @cron-mbt.DateTime::new(2024, 2, 29, hour=9, minute=5)
dt.is_valid()   // true  (2024 is a leap year)
dt.weekday()    // 4     (Thursday; 0 = Sunday .. 6 = Saturday)
dt.to_string()  // "2024-02-29 09:05"
@cron-mbt.DateTime::new(2023, 2, 29).is_valid() // false: no Feb 29 in 2023
```

## API overview

| Function | What it does |
| -------- | ------------ |
| `CronSchedule::parse(expr)` | parse and validate an expression; returns `Result[CronSchedule, CronError]` |
| `schedule.matches(dt)` | does this `DateTime` match the schedule? |
| `schedule.next(from)` | first run strictly after `from`, or `None` if it can never fire |
| `schedule.next_n(from, n)` | up to `n` upcoming runs, in chronological order |
| `schedule.expression()` | the original expression text |
| `DateTime::new(y, m, d, hour~, minute~)` | build a date-time (midnight by default) |
| `dt.is_valid()` | is this a real calendar date-time? |
| `dt.weekday()` | day of the week, 0 = Sunday .. 6 = Saturday |
| `dt.to_string()` | format as `YYYY-MM-DD HH:MM` |
| `is_leap_year(y)`, `days_in_month(y, m)` | Gregorian calendar helpers |
| `CronError::message()` | render a parse error as a human-readable sentence |

## Cron syntax

```
┌───────────── minute (0-59)
│ ┌───────────── hour (0-23)
│ │ ┌───────────── day of month (1-31)
│ │ │ ┌───────────── month (1-12)
│ │ │ │ ┌───────────── day of week (0-7; 0 and 7 are Sunday)
* * * * *
```

Each field is a comma-separated list of items. An item is `*`, a single
value `N`, or a range `A-B`, each optionally followed by `/step`:

| Item     | Meaning                                  |
| -------- | ---------------------------------------- |
| `*`      | every value in the field's range         |
| `*/15`   | every 15, starting from the minimum      |
| `5`      | exactly 5                                |
| `1-5`    | 1, 2, 3, 4, 5                            |
| `1-10/2` | 1, 3, 5, 7, 9                            |
| `5/20`   | from 5 to the maximum, every 20          |
| `1,15`   | 1 and 15 (list of any of the above)      |
| `MON-FRI` | names work in ranges, lists and steps   |
| `?`      | day fields only: "no specific value", same as `*` |

Month and weekday names (`JAN`-`DEC`, `SUN`-`SAT`) are accepted,
case-insensitively, anywhere a number may appear, and the two day
fields also accept `?` as an alias for `*`. `@daily`-style shortcuts
and seconds fields are not supported and are rejected with an error.

## Semantics worth knowing

- **Day-of-month / day-of-week (standard cron OR rule).** When *both*
  day fields are restricted, a day matches if **either** field matches:
  `0 0 15 * 5` fires on the 15th of every month *and* on every Friday.
  When one of them is a star field (`*`, `*/2`, ...), the other field
  alone decides.
- **`next` is strictly after.** If the start time itself matches, you
  get the following run, not the start time.
- **`next` search bound.** The search skips ahead field by field and
  gives up after roughly 8 years — longer than the largest gap a
  satisfiable expression can have (Feb 29 across a non-leap century
  year, 2096 → 2104). A `None` result therefore means the expression
  can never fire (e.g. `0 0 30 2 *`, `0 0 31 4 *`).

## Non-goals

cron-mbt is a pure logic library. It deliberately does **not** provide
a task scheduler, a background daemon, timers, or any I/O — pair it
with your runtime of choice: compute `next`, sleep until then, run
your job.

## Development

```bash
moon build   # compile the library
moon test    # run the unit tests (31 tests: parsing, matching, next, dates)
moon fmt     # format the sources
```

## License

Apache-2.0. See [LICENSE](LICENSE).

The implementation is original. It follows the standard cron syntax
and semantics as established by Vixie cron / POSIX crontab
conventions; no code was copied from other cron libraries.
