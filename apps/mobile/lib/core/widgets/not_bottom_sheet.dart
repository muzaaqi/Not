import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

Future<T?> showNotBottomSheet<T>({
  required BuildContext context,
  String? title,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final viewInsets = MediaQuery.viewInsetsOf(sheetContext);
      return Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: NotBottomSheetFrame(title: title, child: builder(sheetContext)),
      );
    },
  );
}

class NotBottomSheetFrame extends StatelessWidget {
  const NotBottomSheetFrame({super.key, this.title, required this.child});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(NotRadius.card),
        ),
        border: Border(
          top: BorderSide(color: scheme.outlineVariant),
          left: BorderSide(color: scheme.outlineVariant),
          right: BorderSide(color: scheme.outlineVariant),
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            NotSpacing.lg,
            NotSpacing.sm,
            NotSpacing.lg,
            NotSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(NotRadius.pill),
                  ),
                ),
              ),
              if (title != null) ...[
                const SizedBox(height: NotSpacing.md),
                Text(title!, style: textTheme.headlineSmall),
                const SizedBox(height: NotSpacing.md),
              ] else ...[
                const SizedBox(height: NotSpacing.md),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}
