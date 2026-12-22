import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/support_contact.dart';
import '../../domain/version_logic.dart';

/// Data shown by the force-update popup.
class ForceUpdateInfo {
  const ForceUpdateInfo({
    required this.currentVersion,
    required this.newVersion,
    required this.updateUrl,
  });

  final String currentVersion;
  final String newVersion;
  final String updateUrl;

  @override
  bool operator ==(Object other) =>
      other is ForceUpdateInfo &&
      other.currentVersion == currentVersion &&
      other.newVersion == newVersion &&
      other.updateUrl == updateUrl;

  @override
  int get hashCode => Object.hash(currentVersion, newVersion, updateUrl);
}

/// Non-closable update popup: no close icon, barrier tap does
/// nothing (barrierDismissible: false at the showDialog call),
/// and the Android back button is blocked by [PopScope].
/// Only two ways out: Update (opens the update link) or
/// Exit (closes the app).
class ForceUpdateDialog extends StatefulWidget {
  const ForceUpdateDialog({
    super.key,
    required this.info,
    this.onUpdate,
    this.onExit,
  });

  final ForceUpdateInfo info;

  /// Injectable for tests; defaults launch [ForceUpdateInfo.updateUrl]
  /// externally and report success.
  final Future<bool> Function(String url)? onUpdate;

  /// Injectable for tests; defaults to closing the app.
  final VoidCallback? onExit;

  @override
  State<ForceUpdateDialog> createState() => _ForceUpdateDialogState();
}

class _ForceUpdateDialogState extends State<ForceUpdateDialog> {
  bool _launchFailed = false;

  Future<void> _handleUpdate() async {
    final url = widget.info.updateUrl.trim();
    bool ok;
    try {
      ok = widget.onUpdate != null
          ? await widget.onUpdate!(url)
          : await launchUrl(
              Uri.parse(url),
              mode: LaunchMode.externalApplication,
            );
    } catch (_) {
      ok = false;
    }
    if (!ok && mounted) setState(() => _launchFailed = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = widget.info;
    final hasLink = isValidUpdateUrl(info.updateUrl);
    return PopScope(
      canPop: false,
      child: AlertDialog(
        icon: Icon(
          Icons.system_update_outlined,
          size: 40,
          color: theme.colorScheme.primary,
        ),
        title: const Text('Update Required', textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Please update ToolRent to continue.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              'Current version: ${info.currentVersion}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'New version: ${info.newVersion}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (!hasLink) ...[
              const SizedBox(height: 16),
              Text(
                'The update link is not available right now. '
                'Please contact support: $supportPhoneDisplay '
                'or $supportEmailAddress.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ] else if (_launchFailed) ...[
              const SizedBox(height: 16),
              Text(
                'Could not open the update link. Please try '
                'again, or contact support: $supportPhoneDisplay.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(
            onPressed: widget.onExit ?? SystemNavigator.pop,
            child: const Text('Exit'),
          ),
          FilledButton.icon(
            onPressed: hasLink ? _handleUpdate : null,
            icon: const Icon(Icons.download_outlined),
            label: const Text('Update'),
          ),
        ],
      ),
    );
  }
}

/// Shows the [ForceUpdateDialog] over [child] while
/// [updateRequired] is true, driven live by the settings
/// stream: raising the stored version pops it over the home
/// screen without restart, lowering it back dismisses it.
/// The shell stays mounted underneath so no navigation state
/// is lost when the popup goes away.
class ForceUpdateOverlay extends StatefulWidget {
  const ForceUpdateOverlay({
    super.key,
    required this.updateRequired,
    required this.info,
    required this.child,
  });

  final bool updateRequired;
  final ForceUpdateInfo info;
  final Widget child;

  @override
  State<ForceUpdateOverlay> createState() => _ForceUpdateOverlayState();
}

class _ForceUpdateOverlayState extends State<ForceUpdateOverlay> {
  final _infoNotifier = ValueNotifier<ForceUpdateInfo>(
    const ForceUpdateInfo(currentVersion: '', newVersion: '', updateUrl: ''),
  );
  NavigatorState? _navigator;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _infoNotifier.value = widget.info;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDialog());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _navigator = Navigator.of(context, rootNavigator: true);
  }

  @override
  void didUpdateWidget(ForceUpdateOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The dialog route is not a descendant of this widget, so
    // notifying during build would mark it dirty mid-build.
    // Defer both the info update and the show/dismiss sync to
    // after the frame.
    final info = widget.info;
    final requiredChanged = oldWidget.updateRequired != widget.updateRequired;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_infoNotifier.value != info) _infoNotifier.value = info;
      if (requiredChanged) _syncDialog();
    });
  }

  @override
  void dispose() {
    // Gate switched away (maintenance, denied, sign-out) while
    // the popup was up: take the dialog route with us instead
    // of leaving it floating over the next screen.
    if (_dialogOpen) {
      _dialogOpen = false;
      final navigator = _navigator;
      if (navigator != null && navigator.canPop()) {
        navigator.pop();
      }
    }
    _infoNotifier.dispose();
    super.dispose();
  }

  void _syncDialog() {
    if (!mounted) return;
    if (widget.updateRequired && !_dialogOpen) {
      _dialogOpen = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => ValueListenableBuilder<ForceUpdateInfo>(
          valueListenable: _infoNotifier,
          builder: (context, info, _) => ForceUpdateDialog(info: info),
        ),
      ).then((_) => _dialogOpen = false);
    } else if (!widget.updateRequired && _dialogOpen) {
      _dialogOpen = false;
      final navigator = _navigator;
      if (navigator != null && navigator.canPop()) {
        navigator.pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
