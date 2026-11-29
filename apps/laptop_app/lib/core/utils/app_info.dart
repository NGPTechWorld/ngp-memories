/// What the About row shows. Only the product name and a contact address are user-facing: the
/// company name is not shown anywhere in the app. A test keeps [version] equal to `pubspec.yaml`.
abstract final class AppInfo {
  static const String name = 'NGP Memories';
  static const String version = '1.0.1';
  static const String contactEmail = 'info@ngptechworld.com';
}
