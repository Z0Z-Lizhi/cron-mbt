# Changelog

All notable changes to cron-mbt are recorded here.

## 0.1.0 — 2026-11-30

First release: a MoonBit-native library for standard 5-field cron
expressions, with no external dependencies.

### Added

- `CronSchedule::parse` — parse and validate `minute hour
  day-of-month month day-of-week` expressions with the full field
  syntax: `*`, lists (`,`), ranges (`-`) and steps (`/`), including
  combined forms such as `0-30/5` and `5/20`.
- Month and weekday names (`JAN`-`DEC`, `SUN`-`SAT`,
  case-insensitive) anywhere a number may appear, and `?` as an
  alias for `*` in the day-of-month and day-of-week fields.
- Friendly validation errors via `CronError` (`EmptyExpression`,
  `WrongFieldCount`, `InvalidField`) with field name and offending
  text, rendered by `CronError::message`.
- `CronSchedule::matches` with standard cron day-of-month /
  day-of-week semantics (the OR rule when both day fields are
  restricted).
- `CronSchedule::next` — first run strictly after a given time,
  computed by a field-wise search; `None` for expressions that can
  never fire (e.g. February 30th).
- `CronSchedule::next_n` — collect several upcoming run times in
  one call.
- A self-contained `DateTime` type (minute precision) with its own
  civil-date arithmetic: leap years, days-in-month, weekday
  derivation, validity checking and `YYYY-MM-DD HH:MM` formatting.
- Day-of-week accepts both 0 and 7 for Sunday.
