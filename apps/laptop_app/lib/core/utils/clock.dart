/// The current time in UTC, behind a seam for tests.
class Clock {
  const Clock();

  DateTime now() => DateTime.now().toUtc();
}
