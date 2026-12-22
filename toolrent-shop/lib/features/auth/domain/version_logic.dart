/// Pure force-update version logic, unit-tested without Firebase
/// or platform channels.
///
/// Versions use the pubspec format `X.Y.Z` or `X.Y.Z+N`
/// (e.g. `1.0.0+1`). Comparison is semver parts first
/// (major, minor, patch), then the build number `+N`
/// (missing build counts as 0).
///
/// Fail-open rule: an empty or malformed stored version, or an
/// empty/malformed installed version, never blocks the user —
/// a typo in the Admin app must not lock every shop out.
library;

final _versionPattern = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?$');

/// Parsed version parts, or null when [value] is not a valid
/// `X.Y.Z` / `X.Y.Z+N` version.
({int major, int minor, int patch, int build})? parseAppVersion(String value) {
  final match = _versionPattern.firstMatch(value.trim());
  if (match == null) return null;
  return (
    major: int.parse(match.group(1)!),
    minor: int.parse(match.group(2)!),
    patch: int.parse(match.group(3)!),
    build: match.group(4) == null ? 0 : int.parse(match.group(4)!),
  );
}

bool isValidAppVersion(String value) => parseAppVersion(value) != null;

/// Compares [a] to [b]: negative when a < b, 0 when equal,
/// positive when a > b. Returns null when either is malformed.
int? compareAppVersions(String a, String b) {
  final va = parseAppVersion(a);
  final vb = parseAppVersion(b);
  if (va == null || vb == null) return null;
  for (final (x, y) in [
    (va.major, vb.major),
    (va.minor, vb.minor),
    (va.patch, vb.patch),
    (va.build, vb.build),
  ]) {
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

/// Whether the installed build must update: true only when the
/// stored (Admin-set) version is valid and strictly greater
/// than the installed version. Empty/malformed on either side
/// fails open (no block).
bool isUpdateRequired({
  required String installedVersion,
  required String storedVersion,
}) {
  if (storedVersion.trim().isEmpty) return false;
  final comparison = compareAppVersions(storedVersion, installedVersion);
  return comparison != null && comparison > 0;
}

/// Whether [value] is a usable update link: an https URL with
/// a host. Empty/invalid links disable the Update button
/// (the popup then shows support contact instead).
bool isValidUpdateUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
}
