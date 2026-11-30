///|
/// Everything that can go wrong while parsing a cron expression.
///
/// Each variant carries enough context to point at the offending input, and
/// `CronError::message` renders it as a friendly, human-readable sentence.
#derive(Eq, Debug)
pub(all) enum CronError {
  /// The expression was empty or contained only whitespace.
  EmptyExpression
  /// The expression did not have exactly 5 whitespace-separated fields;
  /// the payload is the number of fields that were found.
  WrongFieldCount(Int32)
  /// One field failed to parse. The payloads are the field name
  /// ("minute", "hour", "day-of-month", "month" or "day-of-week") and a
  /// description of what is wrong with it.
  InvalidField(String, String)
}

///|
/// Render the error as a friendly message, e.g.
/// `minute field: value 61 is out of range (0-59)`.
pub fn CronError::message(self : CronError) -> String {
  match self {
    EmptyExpression => "cron expression is empty"
    WrongFieldCount(n) =>
      "cron expression must have exactly 5 fields, but got \{n}"
    InvalidField(field, detail) => "\{field} field: \{detail}"
  }
}
