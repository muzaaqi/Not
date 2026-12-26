abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String welcome = '/welcome';
  static const String projects = '/projects';
  static String projectBoard(String projectId) => '/projects/$projectId';
  static const String active = '/active';
  static const String notes = '/notes';
  static const String settings = '/settings';
}
