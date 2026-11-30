///|
/// Static description of one cron field: its name (for error messages) and
/// the inclusive range of values it accepts.
priv struct FieldSpec {
  name : String
  min : Int32
  max : Int32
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
/// Parse a non-negative decimal integer. Anything that is not a plain run
/// of digits (signs, letters, names like `JAN`) is rejected: this library
/// implements the numeric cron syntax only.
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
/// Parse one comma-separated item of a field (`*`, `*/15`, `3`, `1-5`,
/// `1-10/2`, `5/20`, ...) and mark the values it covers in `values`.
/// For the day-of-week field, the value 7 is normalized to 0 (both mean
/// Sunday) while marking.
fn parse_item(
  item : String,
  spec : FieldSpec,
  is_dow : Bool,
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
  if base == "*" {
    // `*` (with or without a step) spans the field's whole range;
    // lo/hi already hold it.
    ()
  } else {
    let range_parts = split_on(base, '-')
    if range_parts.length() == 1 {
      match parse_number(range_parts[0], spec, item) {
        Ok(n) => {
          lo = n
          // `N/step` means "from N to the maximum, every step";
          // a bare `N` is just the single value.
          hi = if has_step { spec.max } else { n }
        }
        Err(e) => return Err(e)
      }
    } else if range_parts.length() == 2 {
      let a = match parse_number(range_parts[0], spec, item) {
        Ok(n) => n
        Err(e) => return Err(e)
      }
      let b = match parse_number(range_parts[1], spec, item) {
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
/// set. A field counts as a "star" field when its text starts with `*`,
/// matching the convention used by classic cron implementations.
fn parse_field(
  text : String,
  spec : FieldSpec,
  is_dow : Bool,
) -> Result[ParsedField, CronError] {
  // Day-of-week accepts 0-7 while parsing but stores only 0-6.
  let size = if is_dow { 7 } else { spec.max + 1 }
  let values = Array::make(size, false)
  let mut star = false
  let mut first = true
  for c in text {
    if first {
      star = c == '*'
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
    match parse_item(item, spec, is_dow, values) {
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
/// value or a range `a-b`, each optionally followed by `/step`. On failure
/// the returned `CronError` explains exactly which field is wrong and why.
pub fn CronSchedule::parse(expr : String) -> Result[CronSchedule, CronError] {
  let fields = split_fields(expr)
  if fields.length() == 0 {
    return Err(EmptyExpression)
  }
  if fields.length() != 5 {
    return Err(WrongFieldCount(fields.length()))
  }
  let minutes = match
    parse_field(fields[0], { name: "minute", min: 0, max: 59, }, false) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let hours = match
    parse_field(fields[1], { name: "hour", min: 0, max: 23, }, false) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let dom = match
    parse_field(fields[2], { name: "day-of-month", min: 1, max: 31, }, false) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let months = match
    parse_field(fields[3], { name: "month", min: 1, max: 12, }, false) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let dow = match
    parse_field(fields[4], { name: "day-of-week", min: 0, max: 7, }, true) {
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
