import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/widgets/shimmer_skeleton.dart';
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
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Search YouTube', style: text.headlineMedium),
                    const SizedBox(height: 14),
                    Container(
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: c.border),
                      ),
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        textInputAction: TextInputAction.search,
                        style: text.bodyLarge,
                        cursorColor: c.accent,
                        onSubmitted: _submit,
                        decoration: InputDecoration(
                          hintText: 'Lectures, podcasts, videos...',
                          hintStyle: text.bodyMedium?.copyWith(
                            color: c.inkMuted,
                          ),
                          prefixIcon: Icon(
                            LucideIcons.search,
                            size: 19,
                            color: c.inkSecondary,
                          ),
                          suffixIcon: query.isNotEmpty ||
                                  _controller.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear',
                                  onPressed: _clear,
                                  icon: Icon(
                                    LucideIcons.x,
                                    size: 18,
                                    color: c.inkSecondary,
                                  ),
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Filter Pills
            SliverToBoxAdapter(
              child: SizedBox(
                height: 40,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  children: [
                    _SearchFilterChip(
                      label: 'All',
                      active: filter == null,
                      onTap: () =>
                          ref.read(searchFilterProvider.notifier).select(null),
                    ),
                    ...ContentType.values.map(
                      (type) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: _SearchFilterChip(
                          label: type.label,
                          active: filter == type,
                          onTap: () => ref
                              .read(searchFilterProvider.notifier)
                              .select(type),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 12)),

            // Idle / Recent Searches vs Active Results
            if (query.trim().isEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Text('RECENT', style: text.labelSmall),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: recent.map((term) {
                      return GestureDetector(
                        onTap: () => _submit(term),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: c.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.history,
                                size: 14,
                                color: c.inkMuted,
                              ),
                              const SizedBox(width: 8),
                              Text(term, style: text.bodyMedium?.copyWith(color: c.inkPrimary)),
                            ],
                          ),
                        ),
                      );
                    }).toList(growable: false),
                  ),
                ),
              ),
            ] else ...[
              ...switch (resultsAsync) {
                AsyncLoading() => const [
                    SliverToBoxAdapter(child: MediaRowSkeletonList(count: 6)),
                  ],
                AsyncError() => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.circleAlert,
                                size: 30, color: c.destructive),
                            const SizedBox(height: 10),
                            Text('Search failed', style: text.titleMedium),
                            const SizedBox(height: 12),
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
                            Icon(LucideIcons.searchX,
                                size: 30, color: c.inkMuted),
                            const SizedBox(height: 10),
                            Text('No matches for "$query"',
                                style: text.titleMedium),
                            const SizedBox(height: 10),
                            TextButton(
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
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                        child: Text(
                          '${value.length} RESULTS · TAP TO STREAM AUDIO',
                          style: text.labelSmall,
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: value.length,
                      itemBuilder: (context, index) => MediaRowTile(
                        item: value[index],
                        showDivider: index < value.length - 1,
                      ),
                    ),
                  ],
              },
            ],

            const SliverToBoxAdapter(child: SizedBox(height: 168)),
          ],
        ),
      ),
    );
  }
}

class _SearchFilterChip extends StatelessWidget {
  const _SearchFilterChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? c.accentSoft : c.surfaceSubtle,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? c.accent : c.border),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: active ? c.accent : c.inkSecondary,
                fontSize: 12,
              ),
        ),
      ),
    );
  }
}
