import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';

Future<void> showAddToListSheet(
  BuildContext context, {
  required MediaItem item,
}) {
  HapticFeedback.lightImpact();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => AddToListSheet(item: item),
  );
}

class AddToListSheet extends ConsumerStatefulWidget {
  const AddToListSheet({super.key, required this.item});

  final MediaItem item;

  @override
  ConsumerState<AddToListSheet> createState() => _AddToListSheetState();
}

class _AddToListSheetState extends ConsumerState<AddToListSheet> {
  final TextEditingController _nameController = TextEditingController();
  bool _creating = false;
  late ContentType _newListType = widget.item.contentType;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _createAndAdd() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    HapticFeedback.mediumImpact();
    ref.read(mediaListsProvider.notifier).createList(
          name: name,
          accentType: _newListType,
          initialItem: widget.item,
        );
    _nameController.clear();
    setState(() => _creating = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final lists = ref.watch(mediaListsProvider);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Save to List', style: text.titleLarge),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _creating = !_creating);
                },
                icon: Icon(
                  _creating ? LucideIcons.x : LucideIcons.plus,
                  size: 16,
                ),
                label: Text(_creating ? 'Cancel' : 'New List'),
              ),
            ],
          ),
          if (_creating) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _nameController,
                    autofocus: true,
                    style: text.bodyLarge,
                    cursorColor: scheme.primary,
                    onSubmitted: (_) => _createAndAdd(),
                    decoration: InputDecoration(
                      hintText: 'List name',
                      hintStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ContentType.values.map((t) {
                      final selected = t == _newListType;
                      final tint = ContentTypePill.tintFor(t, c);
                      final container = ContentTypePill.containerFor(t, c);
                      return ChoiceChip(
                        label: Text(t.label),
                        selected: selected,
                        selectedColor: container,
                        labelStyle: text.labelSmall?.copyWith(
                          color: selected ? tint : c.inkMuted,
                        ),
                        onSelected: (_) => setState(() => _newListType = t),
                      );
                    }).toList(growable: false),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _createAndAdd,
                      child: const Text('Create & Save'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ] else
            const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: lists.length,
              itemBuilder: (context, index) {
                final list = lists[index];
                final contains = list.items.any((i) => i.id == widget.item.id);
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: index < lists.length - 1 ? 3 : 0,
                  ),
                  child: Material(
                    color: contains
                        ? scheme.primaryContainer.withValues(alpha: 0.45)
                        : scheme.surfaceContainer,
                    borderRadius: expressiveGroupRadius(index, lists.length),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref
                            .read(mediaListsProvider.notifier)
                            .toggleItemInList(list.id, widget.item);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            ExpressiveTypeEmblem(
                              type: list.accentType,
                              size: 38,
                              iconSize: 16,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(list.name, style: text.titleSmall),
                                  Text(
                                    '${list.items.length} tracks',
                                    style: text.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              contains
                                  ? LucideIcons.circleCheck
                                  : LucideIcons.circle,
                              size: 20,
                              color: contains ? scheme.primary : c.inkMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
