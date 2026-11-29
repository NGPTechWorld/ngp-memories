/// What the user chose on first run or in settings. Stored as `settings.json` in the app support
/// folder.
class LaptopSettings {
  const LaptopSettings({
    required this.libraryPath,
    required this.laptopName,
    required this.port,
    required this.languageCode,
  });

  factory LaptopSettings.fromMap(Map<String, Object?> map) => LaptopSettings(
    libraryPath: map['library_path']! as String,
    laptopName: map['laptop_name']! as String,
    port: map['port']! as int,
    languageCode: map['language_code'] as String? ?? defaultLanguageCode,
  );

  /// Fixed so a phone can find the laptop at the same `host:port` after a restart. When it is
  /// taken, the server falls back to a free port for that run only.
  static const int defaultPort = 47321;
  static const String defaultLanguageCode = 'ar';
  static const int minPort = 1024;
  static const int maxPort = 65535;

  final String libraryPath;
  final String laptopName;
  final int port;
  final String languageCode;

  static bool isValidPort(int? port) =>
      port != null && port >= minPort && port <= maxPort;

  LaptopSettings copyWith({
    String? libraryPath,
    String? laptopName,
    int? port,
    String? languageCode,
  }) => LaptopSettings(
    libraryPath: libraryPath ?? this.libraryPath,
    laptopName: laptopName ?? this.laptopName,
    port: port ?? this.port,
    languageCode: languageCode ?? this.languageCode,
  );

  /// True when the running server must restart to apply [other].
  bool needsRestartFor(LaptopSettings other) =>
      libraryPath != other.libraryPath ||
      laptopName != other.laptopName ||
      port != other.port;

  Map<String, Object?> toMap() => {
    'library_path': libraryPath,
    'laptop_name': laptopName,
    'port': port,
    'language_code': languageCode,
  };

  @override
  bool operator ==(Object other) =>
      other is LaptopSettings &&
      other.libraryPath == libraryPath &&
      other.laptopName == laptopName &&
      other.port == port &&
      other.languageCode == languageCode;

  @override
  int get hashCode => Object.hash(libraryPath, laptopName, port, languageCode);
}
