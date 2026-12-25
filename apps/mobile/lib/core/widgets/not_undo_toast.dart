import 'package:material_ui/material_ui.dart';

import '../strings/app_strings.dart';
import '../theme/theme.dart';

ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showNotUndoToast(
  BuildContext context, {
  required String message,
  required VoidCallback onUndo,
  Duration duration = NotDuration.toast,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: duration,
      content: Text(message),
      action: SnackBarAction(label: AppStrings.undo, onPressed: onUndo),
    ),
  );
}
