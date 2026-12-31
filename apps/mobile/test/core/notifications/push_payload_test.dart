import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/notifications/push_payload.dart';

void main() {
  group('PushPayload.tryParse', () {
    test(
      'parses valid push data map and rejects missing or malformed fields',
      () {
        expect(PushPayload.tryParse({}), isNull);
        expect(PushPayload.tryParse({'type': 'task.changed'}), isNull);
        expect(
          PushPayload.tryParse({
            'type': 'task.changed',
            'action': 'created',
            'project_id': '',
            'entity_id': 'task-1',
          }),
          isNull,
        );

        final parsed = PushPayload.tryParse({
          'type': 'task.changed',
          'action': 'created',
          'project_id': 'proj-1',
          'entity_id': 'task-1',
        });
        expect(parsed, isNotNull);
        expect(parsed!.type, 'task.changed');
        expect(parsed.action, 'created');
        expect(parsed.projectId, 'proj-1');
        expect(parsed.entityId, 'task-1');
      },
    );
  });

  group('resolvePushRoute', () {
    test('maps task, project, link, and note events to safe app routes', () {
      expect(
        resolvePushRoute(
          const PushPayload(
            type: 'task.changed',
            action: 'created',
            projectId: 'proj-1',
            entityId: 'task-1',
          ),
        ),
        '/projects/proj-1',
      );
      expect(
        resolvePushRoute(
          const PushPayload(
            type: 'project.changed',
            action: 'updated',
            projectId: 'proj-2',
            entityId: 'proj-2',
          ),
        ),
        '/projects/proj-2',
      );
      expect(
        resolvePushRoute(
          const PushPayload(
            type: 'link.changed',
            action: 'created',
            projectId: 'proj-3',
            entityId: 'link-1',
          ),
        ),
        '/projects/proj-3',
      );
      expect(
        resolvePushRoute(
          const PushPayload(
            type: 'note.changed',
            action: 'updated',
            projectId: 'proj-4',
            entityId: 'note-9',
          ),
        ),
        '/notes/note-9',
      );
      expect(
        resolvePushRoute(
          const PushPayload(
            type: 'note.changed',
            action: 'deleted',
            projectId: 'proj-4',
            entityId: 'note-9',
          ),
        ),
        '/projects/proj-4',
      );
    });
  });
}
