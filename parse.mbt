///|
/// Static description of one cron field: its name (for error messages),
/// the inclusive range of values it accepts, and the textual names it
/// accepts as aliases for values (month and weekday names; empty for
/// purely numeric fields).
priv struct FieldSpec {
  name : String
  min : Int32
  max : Int32
  names : Array[(String, Int32)]
}

///|
/// The result of parsing one field: the set of accepted values plus a flag
/// recording whether the field was written as a "star" field (its text
/// starts with `*`). The star flag drives the standard cron day-of-month /
/// day-of-week interaction; see `CronSchedule::matches`.
priv struct ParsedField {
  values : Array[Bool]
  star : Bool
}

///|
/// Split `s` at every occurrence of the separator character. Always returns
/// at least one part; separators at the edges produce empty parts, which
/// the parser then rejects with a dedicated error.
fn split_on(s : String, sep : Char) -> Array[String] {
  let parts : Array[String] = []
  let mut cur : Array[Char] = []
  for c in s {
    if c == sep {
      parts.push(String::from_array(cur))
      cur = []
    } else {
      cur.push(c)
    }
  }
  parts.push(String::from_array(cur))
  parts
}

///|
/// Split an expression into its whitespace-separated fields. Runs of
/// spaces, tabs and newlines count as one separator, and leading or
/// trailing whitespace is ignored.
fn split_fields(expr : String) -> Array[String] {
  let fields : Array[String] = []
  let mut cur : Array[Char] = []
  for c in expr {
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      if cur.length() > 0 {
        fields.push(String::from_array(cur))
        cur = []
      }
    } else {
      cur.push(c)
    }
  }
  if cur.length() > 0 {
    fields.push(String::from_array(cur))
  }
  fields
}

///|
/// The names the month field accepts, with the value each stands for.
fn month_names() -> Array[(String, Int32)] {
  [
    ("JAN", 1),
    ("FEB", 2),
    ("MAR", 3),
    ("APR", 4),
    ("MAY", 5),
    ("JUN", 6),
    ("JUL", 7),
    ("AUG", 8),
    ("SEP", 9),
    ("OCT", 10),
    ("NOV", 11),
    ("DEC", 12),
  ]
}

///|
/// The names the day-of-week field accepts, with the value each stands
/// for (0 = Sunday, as in the numeric syntax).
fn weekday_names() -> Array[(String, Int32)] {
  [
    ("SUN", 0),
    ("MON", 1),
    ("TUE", 2),
    ("WED", 3),
    ("THU", 4),
    ("FRI", 5),
    ("SAT", 6),
  ]
}

///|
/// Fold an ASCII letter's code to uppercase; anything else is unchanged.
fn ascii_fold(code : Int32) -> Int32 {
  if code >= 'a'.to_int() && code <= 'z'.to_int() {
    code - 32
  } else {
    code
  }
}

///|
/// Whether two strings are equal under ASCII case folding, so `jan`,
/// `Jan` and `JAN` all match the same name.
fn eq_ignore_ascii_case(a : String, b : String) -> Bool {
  let ac : Array[Char] = []
  for c in a {
    ac.push(c)
  }
  let bc : Array[Char] = []
  for c in b {
    bc.push(c)
  }
  if ac.length() != bc.length() {
    return false
  }
  for i in 0..<ac.length() {
    if ascii_fold(ac[i].to_int()) != ascii_fold(bc[i].to_int()) {
      return false
    }
  }
  true
}

///|
/// Parse a non-negative decimal integer. Anything that is not a plain run
/// of digits (signs, letters) is rejected.
fn parse_number(
  text : String,
  spec : FieldSpec,
  item : String,
) -> Result[Int32, CronError] {
  if text == "" {
    return Err(InvalidField(spec.name, "missing number in \"\{item}\""))
  }
  let mut value = 0
  for c in text {
    let code = c.to_int()
    if code < '0'.to_int() || code > '9'.to_int() {
      return Err(
        InvalidField(spec.name, "invalid number \"\{text}\" in \"\{item}\""),
      )
    }
    value = value * 10 + (code - '0'.to_int())
    if value > 100000 {
      return Err(
        InvalidField(
          spec.name,
          "number \"\{text}\" in \"\{item}\" is far too large",
        ),
      )
    }
  }
  Ok(value)
}

///|
/// Parse one value of a field: either a number or one of the field's
/// names (month and weekday fields accept `JAN`-`DEC` and `SUN`-`SAT`,
/// case-insensitively). Tokens that are neither fall through to
/// `parse_number`, so they are rejected with its precise error message.
fn parse_value(
  text : String,
  spec : FieldSpec,
  item : String,
) -> Result[Int32, CronError] {
  for pair in spec.names {
    let (name, value) = pair
    if eq_ignore_ascii_case(text, name) {
      return Ok(value)
    }
  }
  parse_number(text, spec, item)
}

///|
/// Parse one comma-separated item of a field (`*`, `*/15`, `3`, `1-5`,
/// `1-10/2`, `5/20`, ...) and mark the values it covers in `values`.
/// For the day-of-week field, the value 7 is normalized to 0 (both mean
/// Sunday) while marking. Where `allow_question` holds (the two day
/// fields), `?` is accepted as an alias for `*`, as in Quartz cron.
fn parse_item(
  item : String,
  spec : FieldSpec,
  is_dow : Bool,
  allow_question : Bool,
  values : Array[Bool],
) -> Result[Unit, CronError] {
  let slash_parts = split_on(item, '/')
  if slash_parts.length() > 2 {
    return Err(InvalidField(spec.name, "too many '/' in \"\{item}\""))
  }
  let has_step = slash_parts.length() == 2
  let mut step = 1
  if has_step {
    match parse_number(slash_parts[1], spec, item) {
      Ok(n) => step = n
      Err(e) => return Err(e)
    }
    if step < 1 {
      return Err(
        InvalidField(spec.name, "step must be a positive number in \"\{item}\""),
      )
    }
  }
  let base = slash_parts[0]
  let mut lo = spec.min
  let mut hi = spec.max
  if base == "*" || (allow_question && base == "?") {
    // `*` (with or without a step) spans the field's whole range;
    // lo/hi already hold it. `?` means the same in the day fields.
    ()
  } else {
    let range_parts = split_on(base, '-')
    if range_parts.length() == 1 {
      match parse_value(range_parts[0], spec, item) {
        Ok(n) => {
          lo = n
          // `N/step` means "from N to the maximum, every step";
          // a bare `N` is just the single value.
          hi = if has_step { spec.max } else { n }
        }
        Err(e) => return Err(e)
      }
    } else if range_parts.length() == 2 {
      let a = match parse_value(range_parts[0], spec, item) {
        Ok(n) => n
        Err(e) => return Err(e)
      }
      let b = match parse_value(range_parts[1], spec, item) {
        Ok(n) => n
        Err(e) => return Err(e)
      }
      if a > b {
        return Err(
          InvalidField(
            spec.name,
            "range \{a}-\{b} in \"\{item}\" starts after it ends",
          ),
        )
      }
      lo = a
      hi = b
    } else {
      return Err(InvalidField(spec.name, "malformed range in \"\{item}\""))
    }
  }
  if lo < spec.min || lo > spec.max {
    return Err(
      InvalidField(
        spec.name,
        "value \{lo} is out of range (\{spec.min}-\{spec.max}) in \"\{item}\"",
      ),
    )
  }
  if hi < spec.min || hi > spec.max {
    return Err(
      InvalidField(
        spec.name,
        "value \{hi} is out of range (\{spec.min}-\{spec.max}) in \"\{item}\"",
      ),
    )
  }
  let mut v = lo
  while v <= hi {
    let idx = if is_dow && v == 7 { 0 } else { v }
    values[idx] = true
    v = v + step
  }
  Ok(())
}

///|
/// Parse one whole field (a comma-separated list of items) into its value
/// set. A field counts as a "star" field when its text starts with `*`
/// (or with `?` where that alias is allowed), matching the convention
/// used by classic cron implementations.
fn parse_field(
  text : String,
  spec : FieldSpec,
  is_dow : Bool,
  allow_question : Bool,
) -> Result[ParsedField, CronError] {
  // Day-of-week accepts 0-7 while parsing but stores only 0-6.
  let size = if is_dow { 7 } else { spec.max + 1 }
  let values = Array::make(size, false)
  let mut star = false
  let mut first = true
  for c in text {
    if first {
      star = c == '*' || (allow_question && c == '?')
      first = false
    }
  }
  for item in split_on(text, ',') {
    if item == "" {
      return Err(
        InvalidField(
          spec.name,
          "empty item in \"\{text}\" (check for stray commas)",
        ),
      )
    }
    match parse_item(item, spec, is_dow, allow_question, values) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok({ values, star, })
}

///|
/// Parse a standard 5-field cron expression:
///
/// ```
/// ┌───────────── minute (0-59)
/// │ ┌───────────── hour (0-23)
/// │ │ ┌───────────── day of month (1-31)
/// │ │ │ ┌───────────── month (1-12)
/// │ │ │ │ ┌───────────── day of week (0-7, both 0 and 7 mean Sunday)
/// * * * * *
/// ```
///
/// Each field is a comma-separated list of items; an item is `*`, a single
/// value or a range `a-b`, each optionally followed by `/step`. The month
/// field also accepts the names `JAN`-`DEC` and the day-of-week field the
/// names `SUN`-`SAT`, case-insensitively, anywhere a number may appear
/// (e.g. `0 9 * JAN-MAR MON-FRI`). In the two day fields, `?` is accepted
/// as an alias for `*` ("no specific value", as in Quartz cron). On
/// failure the returned `CronError` explains exactly which field is wrong
/// and why.
pub fn CronSchedule::parse(expr : String) -> Result[CronSchedule, CronError] {
  let fields = split_fields(expr)
  if fields.length() == 0 {
    return Err(EmptyExpression)
  }
  if fields.length() != 5 {
    return Err(WrongFieldCount(fields.length()))
  }
  let minutes = match
    parse_field(
      fields[0],
      { name: "minute", min: 0, max: 59, names: [], },
      false,
      false,
    ) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let hours = match
    parse_field(
      fields[1],
      { name: "hour", min: 0, max: 23, names: [], },
      false,
      false,
    ) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let dom = match
    parse_field(
      fields[2],
      { name: "day-of-month", min: 1, max: 31, names: [], },
      false,
      true,
    ) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let months = match
    parse_field(
      fields[3],
      { name: "month", min: 1, max: 12, names: month_names(), },
      false,
      false,
    ) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let dow = match
    parse_field(
      fields[4],
      { name: "day-of-week", min: 0, max: 7, names: weekday_names(), },
      true,
      true,
    ) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  Ok({
    minutes: minutes.values,
    hours: hours.values,
    dom: dom.values,
    months: months.values,
    dow: dow.values,
    dom_star: dom.star,
    dow_star: dow.star,
    expr,
  })
}
