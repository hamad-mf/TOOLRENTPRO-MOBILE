import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/session.dart';
import '../../../auth/domain/shop.dart';
import '../../../rentals/domain/rental_logic.dart';
import '../../../rentals/presentation/screens/checkout_screen.dart';
import '../../data/inventory_repository.dart';
import '../../domain/inventory_logic.dart';
import '../../domain/tool_item.dart';
import '../providers/inventory_provider.dart';
import '../widgets/tool_photo.dart';
import 'tool_form_screen.dart';

/// Tool detail with role-based quick actions:
/// owner/manager edit+delete, counter staff change status,
/// floor staff update condition.
class ToolDetailScreen extends ConsumerWidget {
  const ToolDetailScreen({
    super.key,
    required this.session,
    required this.toolId,
  });

  final ShopSession session;
  final String toolId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toolsState = ref.watch(toolsProvider);
    final categories =
        ref.watch(categoriesProvider).value ?? const <ToolCategory>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Tool Details')),
      body: toolsState.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load tool',
          message: 'Check your connection and try again.',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(toolsProvider),
        ),
        data: (tools) {
          final tool = tools.where((t) => t.id == toolId).firstOrNull;
          if (tool == null) {
            return const EmptyState(
              icon: Icons.build_outlined,
              title: 'Tool not found',
              message: 'This tool may have been deleted.',
            );
          }
          return _body(context, ref, tool, categories);
        },
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    ToolItem tool,
    List<ToolCategory> categories,
  ) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final role = session.role;
    final categoryName =
        categories.where((c) => c.id == tool.categoryId).firstOrNull?.name ??
        tool.categoryName;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (tool.photoUrl != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.network(
              tool.photoUrl!,
              height: 240,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) =>
                  const ToolPhoto(url: null, size: 240, borderRadius: 16),
            ),
          )
        else
          const Center(child: ToolPhoto(url: null, size: 140)),
        const SizedBox(height: 20),
        Text(tool.name, style: theme.textTheme.headlineSmall),
        if (tool.brandModel.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(tool.brandModel, style: theme.textTheme.bodyLarge),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ToolStatusChip(
              label: tool.status.label,
              color: toolStatusColor(tool.status, dark: dark),
            ),
            Chip(
              label: Text('Condition: ${tool.condition.label}'),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            if (categoryName.isNotEmpty)
              Chip(
                label: Text(categoryName),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          child: Column(
            children: [
              _row(
                context,
                'Daily rate',
                '${formatRupees(tool.dailyRate)}/day',
              ),
              _row(
                context,
                'Serial number',
                tool.serialNumber.isEmpty ? '—' : tool.serialNumber,
              ),
              _row(
                context,
                'Condition updated',
                tool.conditionUpdatedBy.isEmpty
                    ? formatInventoryDate(tool.conditionUpdatedAt)
                    : '${tool.conditionUpdatedBy} • '
                          '${formatInventoryDate(tool.conditionUpdatedAt)}',
              ),
              _row(context, 'Added', formatInventoryDate(tool.createdAt)),
              _row(
                context,
                'Last updated',
                formatInventoryDate(tool.updatedAt),
                last: true,
              ),
            ],
          ),
        ),
        if (session.shop.hasFeature(ShopFeature.rentals) &&
            canProcessRentals(role) &&
            tool.status == ToolStatus.available) ...[
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () async {
              final message = await Navigator.of(context).push<String>(
                MaterialPageRoute(
                  builder: (_) =>
                      CheckoutScreen(session: session, initialTool: tool),
                ),
              );
              if (message != null && context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(message)));
              }
            },
            icon: const Icon(Icons.outbound_outlined),
            label: const Text('Rent Out'),
          ),
        ],
        if (canChangeToolStatus(role)) ...[
          const SizedBox(height: 20),
          Text('Change status', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final status in ToolStatus.values)
                ChoiceChip(
                  label: Text(status.label),
                  selected: tool.status == status,
                  onSelected: (selected) {
                    if (selected && status != tool.status) {
                      _run(
                        context,
                        () => ref
                            .read(inventoryRepositoryProvider)
                            .updateToolStatus(session.shop.id, tool.id, status),
                        'Status changed to ${status.label}.',
                      );
                    }
                  },
                ),
            ],
          ),
        ],
        if (canUpdateToolCondition(role)) ...[
          const SizedBox(height: 20),
          Text('Update condition', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final condition in ToolCondition.values)
                ChoiceChip(
                  label: Text(condition.label),
                  selected: tool.condition == condition,
                  onSelected: (selected) {
                    if (selected && condition != tool.condition) {
                      _run(
                        context,
                        () => ref
                            .read(inventoryRepositoryProvider)
                            .updateToolCondition(
                              session.shop.id,
                              tool.id,
                              condition,
                              updatedByName: session.user.displayName,
                            ),
                        'Condition updated to ${condition.label}.',
                      );
                    }
                  },
                ),
            ],
          ),
        ],
        if (canManageTools(role)) ...[
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    final message = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder: (_) =>
                            ToolFormScreen(session: session, tool: tool),
                      ),
                    );
                    if (message != null && context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(message)));
                    }
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _delete(context, ref, tool),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool last = false,
  }) {
    return Column(
      children: [
        ListTile(
          title: Text(label),
          trailing: Text(value, style: Theme.of(context).textTheme.bodyLarge),
        ),
        if (!last) const Divider(height: 1),
      ],
    );
  }

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
    String successMessage,
  ) async {
    try {
      await action();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(successMessage)));
      }
    } on InventoryException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ToolItem tool,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete tool?'),
        content: Text('Delete "${tool.name}"? This cannot be undone.'),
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
          .deleteTool(session.shop.id, tool);
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('"${tool.name}" deleted.')));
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
