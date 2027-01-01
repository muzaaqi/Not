import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/settings/data/app_update_model.dart';
import 'package:not_mobile/features/settings/providers/app_update_providers.dart';
import 'package:not_mobile/features/settings/ui/app_update_sheet.dart';

class _FakeAppUpdateController extends AppUpdateController {
  _FakeAppUpdateController(this._initialState);

  final AppUpdateState _initialState;

  @override
  AppUpdateState build() => _initialState;

  @override
  Future<void> downloadAndInstall() async {}

  @override
  void cancelDownload() {}

  @override
  Future<void> openPermissionSettings() async {}

  @override
  Future<void> dismissCurrentRelease() async {}
}

AppReleaseInfo _sampleRelease() {
  return AppReleaseInfo(
    tagName: 'v0.2.0',
    version: SemVer.tryParse('0.2.0')!,
    name: 'Not 0.2.0',
    notes: 'Added in-app updates.',
    downloadUrl:
        'https://github.com/muzaaqi/Not/releases/download/v0.2.0/not.apk',
    sha256: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
    isPrerelease: false,
  );
}

Widget _wrapSheet(
  AppUpdateState state, {
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      appUpdateControllerProvider.overrideWith(
        () => _FakeAppUpdateController(state),
      ),
    ],
    child: MaterialApp(
      theme: brightness == Brightness.dark ? NotTheme.dark() : NotTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(textScale),
        ),
        child: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: AppUpdateSheetBody(),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('renders available state with changelog and action buttons', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapSheet(
        AppUpdateState(
          phase: AppUpdatePhase.available,
          currentVersion: '0.1.0',
          availableRelease: _sampleRelease(),
        ),
        brightness: Brightness.light,
        textScale: 1.3,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('v0.1.0 → v0.2.0'), findsOneWidget);
    expect(find.text('Added in-app updates.'), findsOneWidget);
    expect(find.text(AppStrings.downloadAndInstall), findsOneWidget);
    expect(find.text(AppStrings.later), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders downloading state with percentage and cancel', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapSheet(
        AppUpdateState(
          phase: AppUpdatePhase.downloading,
          currentVersion: '0.1.0',
          availableRelease: _sampleRelease(),
          downloadProgress: 0.42,
        ),
        brightness: Brightness.dark,
        textScale: 1.3,
      ),
    );
    await tester.pump();

    expect(find.text('${AppStrings.downloadingUpdate} 42%'), findsOneWidget);
    expect(find.text(AppStrings.cancel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders permissionRequired and error states cleanly at 1.3x', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapSheet(
        AppUpdateState(
          phase: AppUpdatePhase.permissionRequired,
          currentVersion: '0.1.0',
          availableRelease: _sampleRelease(),
        ),
        brightness: Brightness.light,
        textScale: 1.3,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.installPermissionTitle), findsOneWidget);
    expect(find.text(AppStrings.openAndroidSettings), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders error state cleanly at 1.3x in dark mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapSheet(
        AppUpdateState(
          phase: AppUpdatePhase.error,
          currentVersion: '0.1.0',
          availableRelease: _sampleRelease(),
          errorMessage: AppStrings.updateChecksumFailed,
        ),
        brightness: Brightness.dark,
        textScale: 1.3,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.updateChecksumFailed), findsOneWidget);
    expect(find.text(AppStrings.retry), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
