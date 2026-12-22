import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/session.dart';
import '../../../auth/domain/shop.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/inventory_logic.dart';
import '../../domain/tool_item.dart';
import '../providers/inventory_provider.dart';
import '../widgets/tool_photo.dart';
import 'tool_detail_screen.dart';
import 'tool_form_screen.dart';

/// Tools inventory: live list, search, status/category filters,
/// usage vs maxTools. Owner/manager add; everyone can view.
class ToolsScreen extends ConsumerStatefulWidget {
  const ToolsScreen({super.key, required this.session});

  final ShopSession session;

  @override
  ConsumerState<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends ConsumerState<ToolsScreen> {
  String _query = '';
  ToolStatus? _statusFilter;
  String? _categoryFilter;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final shop = ref.watch(currentShopProvider).value ?? session.shop;
    final toolsState = ref.watch(toolsProvider);
    final categories =
        ref.watch(categoriesProvider).value ?? const <ToolCategory>[];
    final categoryNames = {for (final c in categories) c.id: c.name};
    final canManage = canManageTools(session.role);
    final isFull = shop.currentToolsCount >= shop.maxTools;
    final showCategories = shop.hasFeature(ShopFeature.categories);

    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: isFull ? null : () => _openForm(context),
              icon: const Icon(Icons.add),
              label: const Text('Add Tool'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.build_outlined),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tools ${shop.currentToolsCount} of '
                            '${shop.maxTools}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: shop.maxTools <= 0
                          ? 0
                          : (shop.currentToolsCount / shop.maxTools)
                                .clamp(0, 1)
                                .toDouble(),
                    ),
                    if (isFull) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Tool limit reached. Contact support to '
                        'increase it before adding more tools.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              hintText: 'Search name, serial, brand',
              leading: const Icon(Icons.search),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _statusFilter == null,
                  onSelected: (_) => setState(() => _statusFilter = null),
                ),
                for (final status in ToolStatus.values) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(status.label),
                    selected: _statusFilter == status,
                    onSelected: (selected) => setState(
                      () => _statusFilter = selected ? status : null,
                    ),
                  ),
                ],
                if (showCategories && categories.isNotEmpty) ...[
                  const SizedBox(width: 16),
                  for (final category in categories) ...[
                    ChoiceChip(
                      label: Text(category.name),
                      selected: _categoryFilter == category.id,
                      onSelected: (selected) => setState(
                        () => _categoryFilter = selected ? category.id : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ],
            ),
          ),
          Expanded(
            child: toolsState.when(
              skipLoadingOnReload: true,
              skipLoadingOnRefresh: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load tools',
                message: 'Check your connection and try again.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(toolsProvider),
              ),
              data: (tools) {
                final visible = filterTools(
                  tools,
                  query: _query,
                  status: _statusFilter,
                  categoryId: _categoryFilter,
                );
                if (tools.isEmpty) {
                  return EmptyState(
                    icon: Icons.build_outlined,
                    title: 'No tools yet',
                    message: canManage
                        ? 'Tap Add Tool to add your first tool.'
                        : 'Your shop owner has not added tools yet.',
                    actionLabel: canManage && !isFull ? 'Add Tool' : null,
                    onAction: canManage && !isFull
                        ? () => _openForm(context)
                        : null,
                  );
                }
                if (visible.isEmpty) {
                  return const EmptyState(
                    icon: Icons.search_off_outlined,
                    title: 'No matches',
                    message: 'No tools match your search or filters.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: visible.length,
                  itemBuilder: (context, index) =>
                      _toolCard(context, visible[index], categoryNames),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolCard(
    BuildContext context,
    ToolItem tool,
    Map<String, String> categoryNames,
  ) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final categoryName = categoryNames[tool.categoryId] ?? tool.categoryName;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                ToolDetailScreen(session: widget.session, toolId: tool.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ToolPhoto(url: tool.displayPhotoUrl, size: 64),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (tool.brandModel.isNotEmpty)
                      Text(
                        tool.brandModel,
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (tool.serialNumber.isNotEmpty)
                      Text(
                        'SN: ${tool.serialNumber}',
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ToolStatusChip(
                          label: tool.status.label,
                          color: toolStatusColor(tool.status, dark: dark),
                        ),
                        if (categoryName.isNotEmpty)
                          Chip(
                            label: Text(categoryName),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${formatRupees(tool.dailyRate)}/day',
                style: theme.textTheme.titleSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openForm(BuildContext context) async {
    final message = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ToolFormScreen(session: widget.session),
      ),
    );
    if (message != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
