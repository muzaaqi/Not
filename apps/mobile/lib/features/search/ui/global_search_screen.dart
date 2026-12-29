import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_error.dart';
import '../../../core/api/api_providers.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/router/app_shell.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/search_repository.dart';

final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  return SearchRepository(dio: ref.watch(dioProvider));
});

class GlobalSearchScreen extends ConsumerStatefulWidget {
  const GlobalSearchScreen({super.key});

  @override
  ConsumerState<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends ConsumerState<GlobalSearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _isLoading = false;
  ApiError? _error;
  List<SearchResultItem> _results = const <SearchResultItem>[];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    _debounce?.cancel();
    setState(() {
      _query = raw.trim();
      _error = null;
    });
    if (_query.isEmpty) {
      setState(() {
        _isLoading = false;
        _results = const <SearchResultItem>[];
      });
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _executeSearch(_query),
    );
  }

  Future<void> _executeSearch(String query) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final items = await ref
          .read(searchRepositoryProvider)
          .search(query: query);
      if (!mounted || query != _query) return;
      setState(() {
        _results = items;
        _isLoading = false;
      });
    } on ApiError catch (error) {
      if (!mounted || query != _query) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    } on Object {
      if (!mounted || query != _query) return;
      setState(() {
        _error = const UnknownApiError(AppStrings.errorLoadSearch);
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            NotSpacing.lg,
            NotSpacing.md,
            NotSpacing.lg,
            NotSpacing.sm,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: NotSizes.minTouchTarget,
            ),
            child: Row(
              children: [
                const NotBrandMark(size: 28, withBackground: true),
                const SizedBox(width: NotSpacing.sm),
                Expanded(
                  child: Text(
                    AppStrings.searchTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.headlineMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            NotSpacing.lg,
            NotSpacing.xs,
            NotSpacing.lg,
            NotSpacing.md,
          ),
          child: NotSearchBar(
            controller: _controller,
            hintText: AppStrings.searchGlobalHint,
            onChanged: _onQueryChanged,
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? NotEmptyState(
                  icon: _error is NetworkError
                      ? LucideIcons.wifiOff
                      : LucideIcons.circleAlert,
                  mediaVariant: NotEmptyMediaVariant.icon,
                  title: AppStrings.errorLoadSearch,
                  description: _error!.message,
                  actionLabel: AppStrings.retry,
                  onAction: () => _executeSearch(_query),
                )
              : _query.isEmpty
              ? const NotEmptyState(
                  icon: LucideIcons.search,
                  mediaVariant: NotEmptyMediaVariant.icon,
                  title: AppStrings.emptySearchTitle,
                  description: AppStrings.emptySearchBody,
                )
              : _results.isEmpty
              ? const NotEmptyState(
                  icon: LucideIcons.searchX,
                  mediaVariant: NotEmptyMediaVariant.icon,
                  title: AppStrings.noSearchResultsTitle,
                  description: AppStrings.noSearchResultsBody,
                )
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    NotSpacing.lg,
                    NotSpacing.xs,
                    NotSpacing.lg,
                    AppShell.bottomClearance +
                        MediaQuery.paddingOf(context).bottom,
                  ),
                  itemCount: _results.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: NotSpacing.sm),
                  itemBuilder: (context, index) {
                    final item = _results[index];
                    final isTask = item.entityType == SearchEntityType.task;
                    return NotCard(
                      size: NotCardSize.sm,
                      onTap: () {
                        final router = GoRouter.maybeOf(context);
                        if (isTask) {
                          router?.push(AppRoutes.projectBoard(item.projectId));
                        } else {
                          router?.push(AppRoutes.noteDetail(item.id));
                        }
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: NotSpacing.xs,
                            runSpacing: NotSpacing.xs,
                            children: [
                              NotBadge(
                                label: isTask
                                    ? AppStrings.quickCaptureTypeTask
                                    : AppStrings.quickCaptureTypeNote,
                                icon: isTask
                                    ? LucideIcons.listTodo
                                    : LucideIcons.notebookText,
                                variant: NotBadgeVariant.outline,
                              ),
                              NotBadge(
                                label: item.projectName,
                                icon: LucideIcons.folder,
                                variant: NotBadgeVariant.neutral,
                              ),
                            ],
                          ),
                          const SizedBox(height: NotSpacing.sm),
                          Text(item.title, style: textTheme.titleSmall),
                          if (item.preview.trim().isNotEmpty) ...[
                            const SizedBox(height: NotSpacing.xxs),
                            Text(
                              item.preview.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
