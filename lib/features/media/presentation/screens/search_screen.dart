import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import '../widgets/media_row_tile.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(searchQueryProvider));
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    HapticFeedback.selectionClick();
    _controller.text = trimmed;
    _focusNode.unfocus();
    ref.read(recentSearchesProvider.notifier).add(trimmed);
    ref.read(searchQueryProvider.notifier).setQuery(trimmed);
  }

  void _clear() {
    HapticFeedback.selectionClick();
    _controller.clear();
    ref.read(searchQueryProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final query = ref.watch(searchQueryProvider);
    final filter = ref.watch(searchFilterProvider);
    final recent = ref.watch(recentSearchesProvider);
    final resultsAsync = ref.watch(searchResultsProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text('Search YouTube', style: text.headlineMedium),
                    ),
                    const SizedBox(height: 14),
                    // True Material 3 Expressive SearchBar with reactive clear button
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _controller,
                      builder: (context, value, _) {
                        return SearchBar(
                          controller: _controller,
                          focusNode: _focusNode,
                          hintText: 'Lectures, podcasts, videos...',
                          leading: Icon(
                            LucideIcons.search,
                            size: 20,
                            color: c.inkSecondary,
                          ),
                          trailing: [
                            if (value.text.isNotEmpty)
                              IconButton(
                                tooltip: 'Clear',
                                onPressed: _clear,
                                icon: Icon(
                                  LucideIcons.x,
                                  size: 18,
                                  color: c.inkSecondary,
                                ),
                              ),
                          ],
                          onSubmitted: _submit,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            // Expressive FilterChip rail
            SliverToBoxAdapter(
              child: SizedBox(
                height: 46,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  children: [
                    FilterChip(
                      label: const Text('All'),
                      selected: filter == null,
                      showCheckmark: false,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        ref.read(searchFilterProvider.notifier).select(null);
                      },
                    ),
                    ...ContentType.values.map(
                      (type) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: FilterChip(
                          label: Text(type.label),
                          selected: filter == type,
                          showCheckmark: false,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            ref
                                .read(searchFilterProvider.notifier)
                                .select(type);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 12)),

            if (query.trim().isEmpty) ...[
              if (recent.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                    child: Row(
                      children: [
                        Text('Recent', style: text.titleLarge),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(recentSearchesProvider.notifier)
                                .clearAll();
                          },
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: recent
                          .map(
                            (term) => InputChip(
                              avatar: Icon(
                                LucideIcons.history,
                                size: 15,
                                color: c.inkMuted,
                              ),
                              label: Text(term),
                              onPressed: () => _submit(term),
                              onDeleted: () => ref
                                  .read(recentSearchesProvider.notifier)
                                  .remove(term),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ),
                ),
              ],
            ] else ...[
              ...switch (resultsAsync) {
                AsyncLoading() => const [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: LoadingIndicator.contained(),
                      ),
                    ),
                  ],
                AsyncError() => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.circleAlert,
                              size: 34,
                              color: c.destructive,
                            ),
                            const SizedBox(height: 12),
                            Text('Search failed', style: text.titleMedium),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: () => ref
                                  .read(searchResultsProvider.notifier)
                                  .retry(),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                AsyncData(:final value) when value.isEmpty => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.searchX,
                              size: 34,
                              color: c.inkMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No matches for "$query"',
                              style: text.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            FilledButton.tonal(
                              onPressed: _clear,
                              child: const Text('Clear Search'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                AsyncData(:final value) => [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                        child: Text(
                          '${value.length} results',
                          style: text.labelMedium,
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: value.length,
                      itemBuilder: (context, index) => MediaRowTile(
                        item: value[index],
                        index: index,
                        count: value.length,
                      ),
                    ),
                  ],
              },
            ],

            const SliverToBoxAdapter(child: SizedBox(height: 190)),
          ],
        ),
      ),
    );
  }
}
