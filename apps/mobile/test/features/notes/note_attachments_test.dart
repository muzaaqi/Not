import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/api/api_error.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/data/note_attachments_repository.dart';
import 'package:not_mobile/features/notes/ui/not_markdown_view.dart';

void main() {
  test('rejects image larger than 5 MB before calling network', () async {
    final repo = NoteAttachmentsRepository(dio: Dio());
    final oversized = Uint8List(maxNoteImageSizeBytes + 1);

    await expectLater(
      repo.uploadNoteImage(
        noteId: 'n-1',
        bytes: oversized,
        contentType: 'image/png',
      ),
      throwsA(isA<ValidationError>()),
    );
  });

  testWidgets('renders fallback label when authenticated image load fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NotTheme.light(),
        home: Scaffold(
          body: NotMarkdownView(
            markdown: '![Diagram](/attachments/proj/img.png)',
            imageLoader: (_) async => null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('[Diagram]'), findsOneWidget);
  });
}
