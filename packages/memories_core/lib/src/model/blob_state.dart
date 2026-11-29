/// Where a blob stands on the laptop. Only [verified] means safe.
enum BlobState {
  missing,
  receiving,
  verified,
  corrupt;

  static BlobState fromName(String name) => BlobState.values.firstWhere(
    (value) => value.name == name,
    orElse: () => throw FormatException('Unknown blob state: $name'),
  );
}
