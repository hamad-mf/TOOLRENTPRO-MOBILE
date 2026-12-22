import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/support_contact.dart';

/// "Contact Customer Service" card with tap-to-call, WhatsApp
/// and email rows, shared by the full-screen blocks
/// (maintenance, payment due) so both always show the same
/// hardcoded support contact from `support_contact.dart`.
class SupportContactCard extends StatelessWidget {
  const SupportContactCard({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open. Please contact us manually.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Contact Customer Service',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 4),
            ListTile(
              leading: const Icon(Icons.call_outlined),
              title: const Text(supportPhoneDisplay),
              subtitle: const Text('Tap to call'),
              onTap: () =>
                  _open(context, Uri.parse('tel:+$supportPhoneDigits')),
            ),
            ListTile(
              leading: const Icon(Icons.chat_outlined),
              title: const Text('WhatsApp'),
              subtitle: const Text(supportPhoneDisplay),
              onTap: () => _open(
                context,
                Uri.parse('https://wa.me/$supportPhoneDigits'),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.email_outlined),
              title: const Text(supportEmailAddress),
              subtitle: const Text('Tap to email'),
              onTap: () =>
                  _open(context, Uri.parse('mailto:$supportEmailAddress')),
            ),
          ],
        ),
      ),
    );
  }
}
