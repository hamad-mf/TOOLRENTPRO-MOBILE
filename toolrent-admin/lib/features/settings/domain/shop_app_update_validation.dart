/// Pure validation for the Shop App Update settings fields,
/// unit-tested without Firebase.
///
/// The stored version uses the pubspec format `X.Y.Z` or
/// `X.Y.Z+N` (e.g. `1.0.0+1`). Empty version disables the
/// force-update check in the Shop app. The update link must
/// be an https URL (usually the Play Store link); it may be
/// left empty, but saving a version without a link warns
/// first — blocked users would have no Update button.
library;

final _versionPattern = RegExp(r'^\d+\.\d+\.\d+(?:\+\d+)?$');

/// Error message for the version field, or null when valid.
/// Empty is valid (force update disabled).
String? validateShopAppVersion(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  if (!_versionPattern.hasMatch(trimmed)) {
    return 'Use the pubspec format, e.g. 1.0.0+1';
  }
  return null;
}

/// Error message for the update-link field, or null when
/// valid. Empty is valid (warned about separately when a
/// version is set).
String? validateShopAppUpdateUrl(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    return 'Enter a full https link, e.g. the Play Store link';
  }
  return null;
}

/// True when saving should warn: a version is set (older
/// installs will be blocked) but there is no update link
/// for the popup's Update button to open.
bool shopAppUpdateNeedsLinkWarning({
  required String version,
  required String updateUrl,
}) => version.trim().isNotEmpty && updateUrl.trim().isEmpty;
