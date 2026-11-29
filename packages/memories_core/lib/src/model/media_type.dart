enum MediaType {
  photo,
  video;

  static MediaType fromName(String name) => MediaType.values.firstWhere(
    (value) => value.name == name,
    orElse: () => throw FormatException('Unknown media type: $name'),
  );
}
