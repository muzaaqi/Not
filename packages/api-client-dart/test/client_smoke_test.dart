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
                'color': null,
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
        'color': null,
        'pinned_at': null,
        'is_context': false,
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

  test(
    'oauth connection DTO accepts allowed_project_ids null and list values',
    () {
      final allProjects = GetOauthConnectionsResponse200DataItem.fromJson({
        'client_id': 'client-1',
        'client_name': 'Gemini',
        'redirect_host': 'gemini.google.com',
        'scopes': ['not:read'],
        'allowed_project_ids': null,
        'created_at': '2027-01-01T00:00:00.000Z',
      });
      expect(allProjects.allowedProjectIds?.value, isNull);

      final scoped = GetOauthConnectionsResponse200DataItem.fromJson({
        'client_id': 'client-2',
        'client_name': 'Claude',
        'redirect_host': 'claude.ai',
        'scopes': ['not:read', 'not:write'],
        'allowed_project_ids': ['00000000-0000-0000-0000-000000000001'],
        'created_at': '2027-01-01T00:00:00.000Z',
      });
      expect(scoped.allowedProjectIds?.value, [
        '00000000-0000-0000-0000-000000000001',
      ]);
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
      'color': 'lavender',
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

  test('post, patch (with explicit null icon), and delete projects serialize wire payloads', () async {
    const projectId = '3f2b8c1e-0b5a-4f0e-9d49-6f1c1f0a0001';
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3001'))
      ..httpClientAdapter = _StubAdapter((options) async {
        requests.add(options);
        if (options.method == 'DELETE') {
          return _jsonResponse({
            'id': projectId,
            'deleted_at': '2026-12-22T09:00:00.000Z',
            'version': 3,
          });
        }
        return _jsonResponse({
          'id': projectId,
          'name': 'Renamed',
          'icon': null,
          'color': null,
          'is_inbox': false,
          'pinned_at': null,
          'archived_at': null,
          'created_by': 'human',
          'created_by_label': null,
          'created_at': '2026-12-20T10:00:00.000Z',
          'updated_at': '2026-12-21T11:30:00.000Z',
          'version': 2,
        }, statusCode: options.method == 'POST' ? 201 : 200);
      });

    final api = Api(dio);
    await api.api.postProjects(
      body: const PostProjectsRequest(name: 'Thesis', icon: (value: 'book')),
    );
    await api.api.patchProjectsByProjectId(
      projectId: projectId,
      body: const PatchProjectsByProjectIdRequest(
        expectedVersion: 2,
        name: 'Renamed',
        icon: (value: null),
      ),
    );
    final deleted = await api.api.deleteProjectsByProjectId(
      projectId: projectId,
      expectedVersion: 2,
    );

    expect(requests, hasLength(3));
    expect(requests[0].method, 'POST');
    expect(requests[0].path, '/projects');
    expect(jsonDecode(requests[0].data as String), {
      'name': 'Thesis',
      'icon': 'book',
    });

    expect(requests[1].method, 'PATCH');
    expect(requests[1].path, '/projects/$projectId');
    expect(jsonDecode(requests[1].data as String), {
      'expected_version': 2,
      'name': 'Renamed',
      'icon': null,
    });

    expect(requests[2].method, 'DELETE');
    expect(requests[2].path, '/projects/$projectId');
    expect(requests[2].queryParameters['expected_version'], 2);
    expect(deleted.version, 3);
  });

  test('generated client covers all 27 REST routes and excludes /mcp and /api/auth', () {
    final clientSource = File('lib/src/default_client/api_client.dart')
        .readAsStringSync();
    const expectedMethods = [
      'getHealth(',
      'getProjects(',
      'postProjects(',
      'getProjectsByProjectId(',
      'deleteProjectsByProjectId(',
      'patchProjectsByProjectId(',
      'getProjectsByProjectIdTasks(',
      'postProjectsByProjectIdTasks(',
      'getTasksActive(',
      'postProjectsByProjectIdTasksReorder(',
      'getTasksByTaskId(',
      'deleteTasksByTaskId(',
      'patchTasksByTaskId(',
      'postTasksByTaskIdMove(',
      'postTasksByTaskIdDuplicate(',
      'getNotes(',
      'getProjectsByProjectIdNotes(',
      'postProjectsByProjectIdNotes(',
      'getNotesByNoteId(',
      'deleteNotesByNoteId(',
      'patchNotesByNoteId(',
      'postNotesByNoteIdMove(',
      'getTasksByTaskIdNotes(',
      'postTasksByTaskIdNotes(',
      'getNotesByNoteIdTasks(',
      'postLinks(',
      'deleteLinksByLinkId(',
    ];
    for (final method in expectedMethods) {
      expect(clientSource, contains(method), reason: 'Missing $method');
    }
    expect(clientSource.contains('/mcp'), isFalse);
    expect(clientSource.contains('/api/auth'), isFalse);
  });
}
