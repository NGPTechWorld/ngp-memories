/// The next local moment on [weekday] at [minuteOfDay] that is strictly after [now].
///
/// Built from calendar fields, so it stays at the chosen wall-clock time across a DST change.
DateTime nextScheduledSlot({
  required DateTime now,
  required int weekday,
  required int minuteOfDay,
}) {
  final hour = minuteOfDay ~/ 60;
  final minute = minuteOfDay % 60;
  final daysAhead = (weekday - now.weekday) % 7;
  var slot = DateTime(now.year, now.month, now.day + daysAhead, hour, minute);
  if (!slot.isAfter(now)) {
    slot = DateTime(slot.year, slot.month, slot.day + 7, hour, minute);
  }
  return slot;
}
