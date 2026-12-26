import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_button.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/projects/ui/project_actions_sheet.dart';
import 'package:not_mobile/features/projects/ui/project_form_sheet.dart';

class _FakeProjectsController extends ProjectsController {
  String? createdName;
  String? updatedProjectId;
  String? updatedName;
  bool? updatedPinned;
  bool? updatedArchived;
  final List<({String projectId, bool? archived})> archiveCalls = [];
  String? deletedProjectId;

  @override
  FutureOr<void> build() {}

  @override
  Future<Project> createProject({required String name, String? icon}) async {
    createdName = name;
    final now = DateTime.utc(2026, 12, 26, 7, 0);
    return Project(
      id: 'proj_new',
      name: name,
      icon: icon,
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateProject({
    required String projectId,
    String? name,
    ({String? value})? icon,
    bool? pinned,
    bool? archived,
  }) async {
    updatedProjectId = projectId;
    updatedName = name;
    updatedPinned = pinned;
    updatedArchived = archived;
    if (archived != null) {
      archiveCalls.add((projectId: projectId, archived: archived));
    }
  }

  @override
  Future<void> deleteProject(String projectId) async {
    deletedProjectId = projectId;
  }
}

Project _project({
  required String id,
  required String name,
  bool isInbox = false,
  DateTime? pinnedAt,
  DateTime? archivedAt,
}) {
  final now = DateTime.utc(2026, 12, 26, 7, 0);
  return Project(
    id: id,
    name: name,
    isInbox: isInbox,
    pinnedAt: pinnedAt,
    archivedAt: archivedAt,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}

Widget _host(
  _FakeProjectsController controller,
  Future<void> Function(BuildContext context) onOpen,
) {
  return ProviderScope(
    overrides: [projectsControllerProvider.overrideWith(() => controller)],
    child: MaterialApp(
      theme: NotTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => onOpen(context),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('create project sheet validates empty name and creates project', (
    tester,
  ) async {
    final controller = _FakeProjectsController();
    await tester.pumpWidget(
      _host(controller, (context) => showCreateProjectSheet(context)),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final submitButton = find.widgetWithText(
      NotButton,
      AppStrings.createProject,
    );
    await tester.tap(submitButton);
    await tester.pump();
    expect(find.text(AppStrings.projectNameRequired), findsOneWidget);
    expect(controller.createdName, isNull);

    await tester.enterText(find.byType(TextField), 'Thesis Draft');
    await tester.tap(submitButton);
    await tester.pumpAndSettle();

    expect(controller.createdName, 'Thesis Draft');
    expect(find.text(AppStrings.projectNameLabel), findsNothing);
  });

  testWidgets('rename project sheet pre-fills name and calls updateProject', (
    tester,
  ) async {
    final controller = _FakeProjectsController();
    final project = _project(id: 'proj_1', name: 'Old Name');
    await tester.pumpWidget(
      _host(
        controller,
        (context) => showRenameProjectSheet(context, project: project),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Old Name'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'New Name');
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();

    expect(controller.updatedProjectId, 'proj_1');
    expect(controller.updatedName, 'New Name');
  });

  testWidgets('actions sheet hides Archive and Delete for General inbox', (
    tester,
  ) async {
    final controller = _FakeProjectsController();
    final inbox = _project(id: 'proj_inbox', name: 'General', isInbox: true);
    await tester.pumpWidget(
      _host(
        controller,
        (context) => showProjectActionsSheet(context, project: inbox),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.pin), findsOneWidget);
    expect(find.text(AppStrings.renameProject), findsOneWidget);
    expect(find.text(AppStrings.archive), findsNothing);
    expect(find.text(AppStrings.delete), findsNothing);
  });

  testWidgets(
    'actions sheet archives non-inbox project and Undo toast unarchives it',
    (tester,
  ) async {
    final controller = _FakeProjectsController();
    final project = _project(id: 'proj_1', name: 'Side Project');
    await tester.pumpWidget(
      _host(
        controller,
        (context) => showProjectActionsSheet(context, project: project),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.archive));
    await tester.pumpAndSettle();

    expect(controller.archiveCalls, [(projectId: 'proj_1', archived: true)]);
    expect(find.text(AppStrings.projectArchived), findsOneWidget);

    await tester.tap(find.text(AppStrings.undo));
    await tester.pumpAndSettle();

    expect(controller.archiveCalls, [
      (projectId: 'proj_1', archived: true),
      (projectId: 'proj_1', archived: false),
    ]);
  });

  testWidgets('actions sheet confirms before deleting non-inbox project', (
    tester,
  ) async {
    final controller = _FakeProjectsController();
    final project = _project(id: 'proj_1', name: 'Side Project');
    await tester.pumpWidget(
      _host(
        controller,
        (context) => showProjectActionsSheet(context, project: project),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.delete));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.deleteProjectConfirmTitle), findsOneWidget);
    expect(controller.deletedProjectId, isNull);

    await tester.tap(find.text(AppStrings.delete));
    await tester.pumpAndSettle();

    expect(controller.deletedProjectId, 'proj_1');
  });
}
