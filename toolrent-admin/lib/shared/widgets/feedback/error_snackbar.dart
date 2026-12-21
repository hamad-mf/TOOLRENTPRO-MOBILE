import 'package:flutter/material.dart';

/// Shows a failure from a repository/Admin API call. Exceptions in
/// this app carry user-facing messages (including the "import the
/// service-account key in Settings" prompt), so [error] is shown
/// as-is.
void showErrorSnackBar(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
}
