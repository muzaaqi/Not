import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_brand_mark.dart';
import 'package:not_mobile/features/auth/ui/splash_screen.dart';

void main() {
  group('NotBrandMark', () {
    testWidgets('renders CustomPaint at requested size with semantics label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: NotTheme.light(),
            home: const Scaffold(
              body: Center(
                child: NotBrandMark(
                  size: 64,
                  withBackground: true,
                  semanticLabel: AppStrings.appName,
                ),
              ),
            ),
          ),
        );

        expect(tester.getSize(find.byType(NotBrandMark)), const Size(64, 64));
        expect(
          find.descendant(
            of: find.byType(NotBrandMark),
            matching: find.byType(CustomPaint),
          ),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(AppStrings.appName), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('renders cleanly without background in Dark mode', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.dark(),
          home: const Scaffold(body: Center(child: NotBrandMark(size: 48))),
        ),
      );

      expect(tester.getSize(find.byType(NotBrandMark)), const Size(48, 48));
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders cleanly with background in Dark mode', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.dark(),
          home: const Scaffold(
            body: Center(child: NotBrandMark(size: 48, withBackground: true)),
          ),
        ),
      );

      expect(tester.getSize(find.byType(NotBrandMark)), const Size(48, 48));
      expect(tester.takeException(), isNull);
    });
  });

  group('SplashScreen', () {
    for (final (label, theme) in [
      ('Light', NotTheme.light()),
      ('Dark', NotTheme.dark()),
    ]) {
      testWidgets(
        'renders centered NotBrandMark on surface in $label at 360px 1.3x',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              builder: (context, child) {
                return MediaQuery(
                  data: const MediaQueryData(
                    size: Size(360, 800),
                    textScaler: TextScaler.linear(1.3),
                    disableAnimations: true,
                  ),
                  child: child!,
                );
              },
              home: const SplashScreen(),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.byType(NotBrandMark), findsOneWidget);
          expect(
            tester.getSize(find.byType(NotBrandMark)),
            const Size(216, 216),
          );
          final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
          expect(
            scaffold.backgroundColor ?? theme.scaffoldBackgroundColor,
            theme.colorScheme.surface,
          );
        },
      );
    }
  });
}
