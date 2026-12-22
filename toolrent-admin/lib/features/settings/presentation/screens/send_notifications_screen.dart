import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../../../shared/widgets/inputs/custom_text_field.dart';
import '../../../shops/domain/shop.dart';
import '../../../shops/presentation/providers/shops_provider.dart';
import '../../data/notification_server_client.dart';
import '../providers/settings_provider.dart';

enum _Audience { allShops, selectShops }

/// Compose and send a push notification to shop devices via
/// the ToolRent server (see [NotificationServerClient]).
class SendNotificationsScreen extends ConsumerStatefulWidget {
  const SendNotificationsScreen({super.key});

  @override
  ConsumerState<SendNotificationsScreen> createState() =>
      _SendNotificationsScreenState();
}

class _SendNotificationsScreenState
    extends ConsumerState<SendNotificationsScreen> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final _searchController = TextEditingController();

  _Audience _audience = _Audience.allShops;
  final Set<String> _selectedShopIds = {};
  String _searchQuery = '';
  bool _sending = false;

  // Inline validation errors, shown after a send attempt and
  // cleared as the user fixes each field.
  String? _titleError;
  String? _bodyError;
  String? _selectionError;

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<Shop> get _activeShops {
    final shops = ref.watch(shopsProvider).where((shop) => shop.active).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return shops;
  }

  bool _validate() {
    setState(() {
      _titleError = _titleController.text.trim().isEmpty
          ? 'Enter a notification title'
          : null;
      _bodyError = _bodyController.text.trim().isEmpty
          ? 'Enter a notification message'
          : null;
      _selectionError =
          _audience == _Audience.selectShops && _selectedShopIds.isEmpty
          ? 'Select at least one shop'
          : null;
    });
    return _titleError == null && _bodyError == null && _selectionError == null;
  }

  Future<void> _handleSend(List<Shop> activeShops) async {
    if (_sending || !_validate()) return;

    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    final all = _audience == _Audience.allShops;
    // Keep selection in shop-list order for a stable payload.
    final shopIds = [
      for (final shop in activeShops)
        if (_selectedShopIds.contains(shop.id)) shop.id,
    ];
    final audienceSummary = all
        ? (activeShops.isEmpty
              ? 'all active shops'
              : 'all ${activeShops.length} active '
                    '${activeShops.length == 1 ? 'shop' : 'shops'}')
        : '${shopIds.length} selected '
              '${shopIds.length == 1 ? 'shop' : 'shops'}';

    final confirmed = await showConfirmDialog(
      context,
      title: 'Send notification?',
      message: 'Send "$title" to $audienceSummary?',
      confirmLabel: 'Send',
    );
    if (!confirmed || !mounted) return;

    setState(() => _sending = true);
    try {
      final result = await ref
          .read(notificationServerClientProvider)
          .send(
            title: title,
            body: body,
            all: all,
            shopIds: all ? null : shopIds,
          );
      if (!mounted) return;
      // Clear the form so the same notification is not resent
      // by an accidental second tap.
      _titleController.clear();
      _bodyController.clear();
      setState(() => _selectedShopIds.clear());
      await _showResultDialog(result);
    } on NotificationSendException catch (e) {
      if (!mounted) return;
      final first = e.errorSummary.isEmpty ? null : e.errorSummary.first;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            first == null
                ? e.message
                : '${e.message}\nError: ${first.code}'
                      '${first.hint == null ? '' : '\n${first.hint}'}',
          ),
          duration: const Duration(seconds: 8),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not send notification: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _showResultDialog(NotificationSendResult result) {
    final noDevices = result.devices == 0;
    final allFailed = !noDevices && result.sent == 0 && result.failed > 0;
    final partiallySent = result.sent > 0 && result.failed > 0;
    final theme = Theme.of(context);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          noDevices
              ? Icons.notifications_off_outlined
              : allFailed
              ? Icons.error_outline
              : Icons.notifications_active_outlined,
          size: 36,
          color: allFailed ? theme.colorScheme.error : null,
        ),
        title: Text(
          noDevices
              ? 'No devices reached'
              : allFailed
              ? 'Notification failed'
              : partiallySent
              ? 'Notification partially sent'
              : 'Notification sent',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (noDevices) ...[
                const Text(
                  'No shop devices are registered yet. Shops must '
                  'open the updated Shop app once and allow '
                  'notifications before they can receive pushes.',
                ),
                const SizedBox(height: 16),
              ],
              Text('Target shops: ${result.targetShops}'),
              Text('Devices: ${result.devices}'),
              Text('Sent: ${result.sent}'),
              Text('Failed: ${result.failed}'),
              Text('Invalid tokens removed: ${result.invalidRemoved}'),
              if (result.errorSummary.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Errors',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.error,
                  ),
                ),
                const SizedBox(height: 4),
                for (final error in result.errorSummary) ...[
                  Text(
                    '${error.code} ×${error.count}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (error.hint != null)
                    Text(
                      error.hint!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeShops = _activeShops;
    final query = _searchQuery.trim().toLowerCase();
    final visibleShops = query.isEmpty
        ? activeShops
        : activeShops
              .where((shop) => shop.name.toLowerCase().contains(query))
              .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Send Notifications')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Push Notification',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sent to the Shop app on shop devices. '
                      'Shops only receive it after opening the '
                      'updated Shop app once and allowing '
                      'notifications.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    CustomTextField(
                      controller: _titleController,
                      label: 'Title',
                      hint: 'e.g. Scheduled maintenance tonight',
                      prefixIcon: Icons.title_outlined,
                      enabled: !_sending,
                      errorText: _titleError,
                      onChanged: (_) {
                        if (_titleError != null) {
                          setState(() => _titleError = null);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    CustomTextField(
                      controller: _bodyController,
                      label: 'Message',
                      hint: 'Notification message…',
                      prefixIcon: Icons.message_outlined,
                      enabled: !_sending,
                      maxLines: 4,
                      keyboardType: TextInputType.multiline,
                      errorText: _bodyError,
                      onChanged: (_) {
                        if (_bodyError != null) {
                          setState(() => _bodyError = null);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Audience',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    RadioGroup<_Audience>(
                      groupValue: _audience,
                      onChanged: (value) {
                        if (_sending || value == null) return;
                        setState(() {
                          _audience = value;
                          _selectionError = null;
                        });
                      },
                      child: Column(
                        children: [
                          RadioListTile<_Audience>(
                            value: _Audience.allShops,
                            enabled: !_sending,
                            contentPadding: EdgeInsets.zero,
                            title: const Text('All shops'),
                            subtitle: Text(
                              activeShops.isEmpty
                                  ? 'Every active shop'
                                  : 'Every active shop '
                                        '(${activeShops.length})',
                            ),
                          ),
                          RadioListTile<_Audience>(
                            value: _Audience.selectShops,
                            enabled: !_sending,
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Select shops'),
                            subtitle: const Text(
                              'Choose specific active shops',
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_audience == _Audience.selectShops) ...[
                      const SizedBox(height: 8),
                      CustomTextField(
                        controller: _searchController,
                        label: 'Search shops',
                        prefixIcon: Icons.search,
                        enabled: !_sending,
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                      ),
                      const SizedBox(height: 8),
                      // Wrap (not Row): the theme's 100px-minimum
                      // TextButtons plus the count overflow a
                      // 360px card at large text scales.
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton(
                            onPressed: _sending || activeShops.isEmpty
                                ? null
                                : () => setState(() {
                                    _selectedShopIds
                                      ..clear()
                                      ..addAll(
                                        activeShops.map((shop) => shop.id),
                                      );
                                    _selectionError = null;
                                  }),
                            child: const Text('Select all'),
                          ),
                          TextButton(
                            onPressed: _sending || _selectedShopIds.isEmpty
                                ? null
                                : () => setState(_selectedShopIds.clear),
                            child: const Text('Select none'),
                          ),
                          Text(
                            '${_selectedShopIds.length} selected',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      if (_selectionError != null) ...[
                        Text(
                          _selectionError!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (activeShops.isEmpty)
                        const ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.store_outlined),
                          title: Text('No active shops found.'),
                        )
                      else if (visibleShops.isEmpty)
                        const ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.search_off_outlined),
                          title: Text('No shops match your search.'),
                        )
                      else
                        for (final shop in visibleShops)
                          CheckboxListTile(
                            value: _selectedShopIds.contains(shop.id),
                            enabled: !_sending,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(shop.name),
                            subtitle: shop.phone.trim().isEmpty
                                ? null
                                : Text(shop.phone),
                            onChanged: (checked) => setState(() {
                              if (checked ?? false) {
                                _selectedShopIds.add(shop.id);
                              } else {
                                _selectedShopIds.remove(shop.id);
                              }
                              if (_selectedShopIds.isNotEmpty) {
                                _selectionError = null;
                              }
                            }),
                          ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            PrimaryButton(
              label: 'Send Notification',
              onPressed: _sending ? null : () => _handleSend(activeShops),
              isLoading: _sending,
              isFullWidth: true,
              icon: Icons.send_outlined,
            ),
          ],
        ),
      ),
    );
  }
}
