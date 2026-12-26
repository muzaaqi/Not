import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

Future<T?> showNotBottomSheet<T>({
  required BuildContext context,
  String? title,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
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
          top: Radius.circular(NotRadius.xl4),
        ),
        border: Border(
          top: BorderSide(
            color: NotBorder.ringColor(scheme),
            width: NotBorder.width,
          ),
          left: BorderSide(
            color: NotBorder.ringColor(scheme),
            width: NotBorder.width,
          ),
          right: BorderSide(
            color: NotBorder.ringColor(scheme),
            width: NotBorder.width,
          ),
        ),
        boxShadow: NotShadows.sheet(scheme),
      ),
      child: Material(
        type: MaterialType.transparency,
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
                    width: NotSizes.sheetHandleWidth,
                    height: NotSizes.sheetHandleHeight,
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(NotRadius.full),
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
      ),
    );
  }
}
