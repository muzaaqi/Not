import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/widgets.dart';

void main() {
  testWidgets(
    'renders 7 swatches with 48dp targets and checkmark on selected',
    (tester) async {
      NotCardColor? lastSelected = NotCardColor.slate;

      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return NotColorSwatchPicker(
                  selectedColor: lastSelected,
                  onSelected: (next) => setState(() => lastSelected = next),
                );
              },
            ),
          ),
        ),
      );

      expect(find.byIcon(LucideIcons.check), findsOneWidget);
      expect(find.bySemanticsLabel('Default'), findsOneWidget);
      expect(find.bySemanticsLabel('Lavender'), findsOneWidget);
      expect(find.bySemanticsLabel('Rose'), findsOneWidget);

      final size = tester.getSize(find.bySemanticsLabel('Lavender'));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));

      await tester.tap(find.bySemanticsLabel('Lavender'));
      await tester.pump();
      expect(lastSelected, NotCardColor.lavender);

      await tester.tap(find.bySemanticsLabel('Default'));
      await tester.pump();
      expect(lastSelected, isNull);
    },
  );

  testWidgets('renders without overflow at 360x800 and 1.3x text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in [NotTheme.light(), NotTheme.dark()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(NotSpacing.lg),
                child: NotColorSwatchPicker(
                  selectedColor: NotCardColor.rose,
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });
}
