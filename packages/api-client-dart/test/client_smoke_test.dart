import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:not_api_client/not_api_client.dart';
import 'package:test/test.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._onFetch);

  final Future<ResponseBody> Function(RequestOptions options) _onFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _onFetch(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  test(
    'getProjects sends query params and parses snake_case envelope',
    () async {
      RequestOptions? captured;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3001'))
        ..httpClientAdapter = _StubAdapter((options) async {
          captured = options;
          return _jsonResponse({
            'items': [
              {
                'id': '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001',
                'name': 'General',
                'icon': null,
                'is_inbox': true,
                'pinned_at': null,
                'archived_at': null,
                'created_by': 'human',
                'created_by_label': null,
                'created_at': '2026-12-20T10:00:00.000Z',
                'updated_at': '2026-12-21T11:30:00.000Z',
                'version': 1,
              },
            ],
            'next_cursor': 'cursor-abc',
          });
        });

      final api = Api(dio);
      final response = await api.api.getProjects(
        includeArchived: GetProjectsIncludeArchived.true2,
        limit: 20,
        cursor: 'prev-cursor',
      );

      expect(captured?.path, '/projects');
      expect(captured?.queryParameters['include_archived'], 'true');
      expect(captured?.queryParameters['limit'], 20);
      expect(captured?.queryParameters['cursor'], 'prev-cursor');
      expect(response.nextCursor, 'cursor-abc');
      expect(response.items, hasLength(1));
      expect(response.items.first.isInbox, isTrue);
      expect(response.items.first.name, 'General');
      expect(response.items.first.version, 1);

      final roundTripped = response.toJson();
      expect(roundTripped['next_cursor'], 'cursor-abc');
      final items = roundTripped['items'] as List<Object?>;
      final firstItem = items.first as Map<String, Object?>;
      expect(firstItem['is_inbox'], isTrue);
      expect(firstItem['created_by_label'], isNull);
    },
  );

  test(
    'note summary DTO exposes body_preview and omits body_markdown',
    () async {
      final rawNoteSummary = <String, Object?>{
        'id': '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0002',
        'project_id': '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001',
        'title': 'Context',
        'body_preview': 'Short preview',
        'pinned_at': null,
        'created_by': 'agent',
        'created_by_label': 'claude',
        'created_at': '2026-12-20T10:00:00.000Z',
        'updated_at': '2026-12-21T11:30:00.000Z',
        'version': 2,
      };

      final dto = GetNotesResponse200ItemsItem.fromJson(rawNoteSummary);
      expect(dto.bodyPreview, 'Short preview');
      expect(dto.createdByLabel, 'claude');
      final serialized = dto.toJson();
      expect(serialized['body_preview'], 'Short preview');
      expect(serialized.containsKey('body_markdown'), isFalse);
      expect(serialized['project_id'], rawNoteSummary['project_id']);
    },
  );

  test('task DTO round-trips snake_case wire fields', () {
    final rawTask = <String, Object?>{
      'id': '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0003',
      'project_id': '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001',
      'parent_id': null,
      'title': 'Ship Dart client',
      'status': 'doing',
      'description': 'Generated with swagger_parser',
      'position': 1024,
      'created_by': 'human',
      'created_by_label': null,
      'created_at': '2026-12-20T10:00:00.000Z',
      'updated_at': '2026-12-21T11:30:00.000Z',
      'version': 3,
    };

    final dto = GetProjectsByProjectIdTasksResponse200ItemsItem.fromJson(
      rawTask,
    );
    expect(
      dto.status,
      GetProjectsByProjectIdTasksResponse200ItemsItemStatus.doing,
    );
    final serialized = dto.toJson();
    expect(serialized['project_id'], rawTask['project_id']);
    expect(serialized['parent_id'], isNull);
    expect(serialized['created_by'], 'human');
    expect(serialized['position'], 1024);
  });

  test('PatchProjectsByProjectIdRequest distinguishes omitted icon from explicit null', () {
    const omitted = PatchProjectsByProjectIdRequest(expectedVersion: 2);
    expect(omitted.toJson(), {'expected_version': 2});

    const cleared = PatchProjectsByProjectIdRequest(
      expectedVersion: 2,
      icon: (value: null),
    );
    expect(cleared.toJson(), {'expected_version': 2, 'icon': null});

    const setIcon = PatchProjectsByProjectIdRequest(
      expectedVersion: 2,
      icon: (value: 'star'),
    );
    expect(setIcon.toJson(), {'expected_version': 2, 'icon': 'star'});
  });

  test(
    'generated client covers REST routes and excludes /mcp and /api/auth',
    () {
      final clientSource = File('lib/src/default_client/api_client.dart')
          .readAsStringSync();
      expect(clientSource, contains('getHealth('));
      expect(clientSource, contains('getProjects('));
      expect(clientSource, contains('getTasksActive('));
      expect(clientSource, contains('postTasksByTaskIdMove('));
      expect(clientSource, contains('postTasksByTaskIdDuplicate('));
      expect(clientSource, contains('postProjectsByProjectIdTasksReorder('));
      expect(clientSource, contains('getNotes('));
      expect(clientSource, contains('postLinks('));
      expect(clientSource, contains('deleteLinksByLinkId('));
      expect(clientSource.contains('/mcp'), isFalse);
      expect(clientSource.contains('/api/auth'), isFalse);
    },
  );
}
