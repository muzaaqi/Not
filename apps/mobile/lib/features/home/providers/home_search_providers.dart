import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/api/api_providers.dart';
import '../../search/data/search_repository.dart';

part 'home_search_providers.g.dart';

enum HomeSearchFilter {
  all,
  tasks,
  notes;

  String get wireValue => name;
}

@Riverpod(keepAlive: true)
SearchRepository searchRepository(Ref ref) {
  return SearchRepository(dio: ref.watch(dioProvider));
}

@riverpod
class HomeSearchController extends _$HomeSearchController {
  int _requestSequence = 0;

  @override
  AsyncValue<List<SearchResultItem>> build() {
    return const AsyncData<List<SearchResultItem>>(<SearchResultItem>[]);
  }

  Future<void> search({
    required String query,
    required HomeSearchFilter filter,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      clear();
      return;
    }
    final requestId = ++_requestSequence;
    state = const AsyncLoading<List<SearchResultItem>>();
    try {
      final results = await ref
          .read(searchRepositoryProvider)
          .search(query: trimmed, type: filter.wireValue);
      if (requestId != _requestSequence || !ref.mounted) {
        return;
      }
      state = AsyncData<List<SearchResultItem>>(results);
    } on Object catch (error, stackTrace) {
      if (requestId != _requestSequence || !ref.mounted) {
        return;
      }
      state = AsyncError<List<SearchResultItem>>(error, stackTrace);
    }
  }

  void clear() {
    _requestSequence += 1;
    state = const AsyncData<List<SearchResultItem>>(<SearchResultItem>[]);
  }
}
