import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/widgets/content_type_pill.dart';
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
    final text = Theme.of(context).textTheme;
    final lists = ref.watch(mediaListsProvider);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('Save to List', style: text.titleLarge),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _creating = !_creating);
                },
                icon: Icon(
                  _creating ? LucideIcons.x : LucideIcons.plus,
                  size: 16,
                  color: c.accent,
                ),
                label: Text(
                  _creating ? 'Cancel' : 'New List',
                  style: text.labelLarge?.copyWith(color: c.accent),
                ),
              ),
            ],
          ),
          if (_creating) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _nameController,
                    autofocus: true,
                    style: text.bodyLarge,
                    cursorColor: c.accent,
                    onSubmitted: (_) => _createAndAdd(),
                    decoration: InputDecoration(
                      hintText: 'List name',
                      hintStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      ...ContentType.values.map((t) {
                        final selected = t == _newListType;
                        final tint = ContentTypePill.tintFor(t, c);
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: GestureDetector(
                            onTap: () => setState(() => _newListType = t),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? tint.withValues(alpha: 0.18)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: selected ? tint : c.border,
                                ),
                              ),
                              child: Text(
                                t.label,
                                style: text.labelSmall?.copyWith(
                                  color: selected ? tint : c.inkMuted,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                      const Spacer(),
                      FilledButton(
                        onPressed: _createAndAdd,
                        style: FilledButton.styleFrom(
                          backgroundColor: c.accent,
                          foregroundColor: c.canvas,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          minimumSize: const Size(0, 34),
                        ),
                        child: const Text('Create'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ] else
            const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: lists.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: c.border),
              itemBuilder: (context, index) {
                final list = lists[index];
                final contains = list.items.any((i) => i.id == widget.item.id);
                final tint = ContentTypePill.tintFor(list.accentType, c);

                return InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref
                        .read(mediaListsProvider.notifier)
                        .toggleItemInList(list.id, widget.item);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: tint.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            LucideIcons.listMusic,
                            size: 18,
                            color: tint,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(list.name, style: text.titleSmall),
                              Text(
                                '${list.items.length} items',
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
                          color: contains ? c.accent : c.inkMuted,
                        ),
                      ],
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
