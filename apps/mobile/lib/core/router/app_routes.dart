abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String welcome = '/welcome';
  static const String projects = '/projects';
  static String projectBoard(String projectId) => '/projects/$projectId';
  static const String active = '/active';
  static const String notes = '/notes';
  static String noteDetail(String noteId) => '/notes/$noteId';
  static const String settings = '/settings';
  static const String agentActivity = '/settings/agent-activity';
  static const String trash = '/settings/trash';
  static const String search = '/search';
}
