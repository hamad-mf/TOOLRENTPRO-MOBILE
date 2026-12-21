import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../domain/shop.dart';
import '../providers/shops_provider.dart';
import '../widgets/shop_card.dart';
import 'shop_detail_screen.dart';
import 'shop_form_screen.dart';

enum _ShopFilter {
  all('All'),
  active('Active'),
  suspended('Suspended'),
  basic('Basic Plan'),
  standard('Standard Plan'),
  premium('Premium Plan');

  const _ShopFilter(this.label);

  final String label;

  bool matches(Shop shop) {
    switch (this) {
      case _ShopFilter.all:
        return true;
      case _ShopFilter.active:
        return shop.active;
      case _ShopFilter.suspended:
        return !shop.active;
      case _ShopFilter.basic:
        return shop.plan == ShopPlan.basic;
      case _ShopFilter.standard:
        return shop.plan == ShopPlan.standard;
      case _ShopFilter.premium:
        return shop.plan == ShopPlan.premium;
    }
  }
}

/// Shops management screen: search, filter, inspect, create,
/// edit, suspend/activate and delete shops (mock data for now).
class ShopsScreen extends ConsumerStatefulWidget {
  const ShopsScreen({super.key});

  @override
  ConsumerState<ShopsScreen> createState() => _ShopsScreenState();
}

class _ShopsScreenState extends ConsumerState<ShopsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  _ShopFilter _filter = _ShopFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCreate() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ShopFormScreen()),
    );
  }

  void _openDetail(Shop shop) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ShopDetailScreen(shopId: shop.id)),
    );
  }

  void _openEdit(Shop shop) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ShopFormScreen(shop: shop)),
    );
  }

  Future<void> _toggleActive(Shop shop) async {
    final confirmed = await showConfirmDialog(
      context,
      title: shop.active ? 'Suspend shop?' : 'Activate shop?',
      message: shop.active
          ? '"${shop.name}" users will not be able to sign in until '
                'the shop is activated again.'
          : '"${shop.name}" users will be able to sign in again.',
      confirmLabel: shop.active ? 'Suspend' : 'Activate',
      destructive: shop.active,
    );
    if (!confirmed || !mounted) return;
    await ref.read(shopsProvider.notifier).setActive(shop.id, !shop.active);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(shop.active ? 'Shop suspended' : 'Shop activated'),
      ),
    );
  }

  Future<void> _delete(Shop shop) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete shop?',
      message:
          '"${shop.name}" and its platform access will be removed. '
          'This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(shopsProvider.notifier).deleteShop(shop.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Shop deleted')));
  }

  void _clearFilters() {
    setState(() {
      _query = '';
      _searchController.clear();
      _filter = _ShopFilter.all;
    });
  }

  @override
  Widget build(BuildContext context) {
    final shops = ref.watch(shopsProvider);
    final filtered = shops.where((shop) {
      final query = _query.trim().toLowerCase();
      final matchesQuery =
          query.isEmpty ||
          shop.name.toLowerCase().contains(query) ||
          shop.slug.toLowerCase().contains(query);
      return matchesQuery && _filter.matches(shop);
    }).toList();

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search shops by name or slug',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: _ShopFilter.values
                  .map(
                    (filter) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(filter.label),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: shops.isEmpty
                ? EmptyState(
                    icon: Icons.store,
                    title: 'No shops yet',
                    message: 'Create your first shop to get started with the platform',
                    actionLabel: 'Create Shop',
                    onAction: _openCreate,
                  )
                : filtered.isEmpty
                ? EmptyState(
                    icon: Icons.search_off,
                    title: 'No matching shops',
                    message: 'No shops match your search and filters.',
                    actionLabel: 'Clear Filters',
                    onAction: _clearFilters,
                  )
                : RefreshIndicator(
                    onRefresh: () => ref.read(shopsProvider.notifier).load(),
                    child: ListView.builder(
                      padding: const EdgeInsets.only(top: 8, bottom: 88),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final shop = filtered[index];
                        return TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: Duration(milliseconds: 300 + (index * 60)),
                          curve: Curves.easeOut,
                          builder: (context, value, child) {
                            return Opacity(
                              opacity: value,
                              child: Transform.translate(
                                offset: Offset(0, 16 * (1 - value)),
                                child: child,
                              ),
                            );
                          },
                          child: ShopCard(
                            shop: shop,
                            onTap: () => _openDetail(shop),
                            onEdit: () => _openEdit(shop),
                            onToggleActive: () => _toggleActive(shop),
                            onDelete: () => _delete(shop),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        icon: const Icon(Icons.add),
        label: const Text('Create Shop'),
      ),
    );
  }
}
