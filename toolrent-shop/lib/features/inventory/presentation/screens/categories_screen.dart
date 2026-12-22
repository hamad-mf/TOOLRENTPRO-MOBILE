import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/session.dart';
import '../../data/inventory_repository.dart';
import '../../domain/inventory_logic.dart';
import '../../domain/tool_item.dart';
import '../providers/inventory_provider.dart';

/// Categories list. Owner/manager add/edit/delete; everyone else
/// can view. Delete is blocked while tools use the category.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key, required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canManage = canManageCategories(session.role);
    final categoriesState = ref.watch(categoriesProvider);
    final tools = ref.watch(toolsProvider).value ?? const <ToolItem>[];
    final counts = toolCountsByCategory(tools);

    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add Category'),
            )
          : null,
      body: categoriesState.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load categories',
          message: 'Check your connection and try again.',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(categoriesProvider),
        ),
        data: (categories) {
          if (categories.isEmpty) {
            return EmptyState(
              icon: Icons.category_outlined,
              title: 'No categories yet',
              message: canManage
                  ? 'Create categories to organize your tools, '
                        'e.g. Power Drills, Ladders, Generators.'
                  : 'Your shop owner has not created categories yet.',
              actionLabel: canManage ? 'Add Category' : null,
              onAction: canManage ? () => _openForm(context, ref) : null,
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: categories.length,
            itemBuilder: (context, index) {
              final category = categories[index];
              final count = counts[category.id] ?? 0;
              final color = Color(category.colorValue);
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: color.withValues(alpha: 0.15),
                    child: Icon(categoryIcon(category.iconKey), color: color),
                  ),
                  title: Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${category.slug} • $count '
                    '${count == 1 ? 'tool' : 'tools'}',
                  ),
                  trailing: canManage
                      ? PopupMenuButton<String>(
                          tooltip: 'Category actions',
                          onSelected: (action) {
                            if (action == 'edit') {
                              _openForm(context, ref, category: category);
                            } else if (action == 'delete') {
                              _delete(context, ref, category, count);
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: ListTile(
                                leading: Icon(Icons.edit_outlined),
                                title: Text('Edit'),
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: ListTile(
                                leading: Icon(Icons.delete_outline),
                                title: Text('Delete'),
                              ),
                            ),
                          ],
                        )
                      : null,
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, {
    ToolCategory? category,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CategoryFormDialog(session: session, category: category),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            category == null ? 'Category created.' : 'Category updated.',
          ),
        ),
      );
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ToolCategory category,
    int toolCount,
  ) async {
    if (toolCount > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cannot delete "${category.name}" — $toolCount '
            '${toolCount == 1 ? 'tool uses' : 'tools use'} this category.',
          ),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete category?'),
        content: Text('Delete "${category.name}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(inventoryRepositoryProvider)
          .deleteCategory(session.shop.id, category);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('"${category.name}" deleted.')));
      }
    } on InventoryException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
}

class _CategoryFormDialog extends ConsumerStatefulWidget {
  const _CategoryFormDialog({required this.session, this.category});

  final ShopSession session;
  final ToolCategory? category;

  @override
  ConsumerState<_CategoryFormDialog> createState() =>
      _CategoryFormDialogState();
}

class _CategoryFormDialogState extends ConsumerState<_CategoryFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late String _iconKey;
  late int _colorValue;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.category?.name ?? '');
    _iconKey = widget.category?.iconKey ?? 'build';
    _colorValue = widget.category?.colorValue ?? categoryColors.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(inventoryRepositoryProvider);
    try {
      if (widget.category == null) {
        await repo.createCategory(
          widget.session.shop.id,
          name: _nameController.text,
          iconKey: _iconKey,
          colorValue: _colorValue,
        );
      } else {
        await repo.updateCategory(
          widget.session.shop.id,
          widget.category!.id,
          name: _nameController.text,
          iconKey: _iconKey,
          colorValue: _colorValue,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on InventoryException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(_colorValue);
    return AlertDialog(
      title: Text(widget.category == null ? 'Add Category' : 'Edit Category'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Category name *',
                  hintText: 'e.g. Power Drills',
                ),
                textCapitalization: TextCapitalization.words,
                validator: validateCategoryName,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Text(
                'Slug: ${categorySlug(_nameController.text)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Text('Icon', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in categoryIcons.entries)
                    ChoiceChip(
                      label: Icon(entry.value, size: 20),
                      selected: _iconKey == entry.key,
                      onSelected: (_) => setState(() => _iconKey = entry.key),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Color', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final value in categoryColors)
                    InkWell(
                      onTap: () => setState(() => _colorValue = value),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Color(value),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _colorValue == value
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: _colorValue == value
                            ? const Icon(
                                Icons.check,
                                color: Colors.white,
                                size: 18,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color.withValues(alpha: 0.15),
                    child: Icon(categoryIcon(_iconKey), color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _nameController.text.trim().isEmpty
                          ? 'Preview'
                          : _nameController.text.trim(),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}
