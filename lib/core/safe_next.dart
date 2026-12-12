/// Parameter `next` hanya boleh berupa path internal aplikasi. Selain itu diganti `/`
/// supaya tidak bisa dipakai sebagai open redirect.
String safeNext(String? next) {
  if (next == null || next.isEmpty) return '/';
  if (!next.startsWith('/') || next.startsWith('//')) return '/';
  if (next.contains(r'\') || RegExp(r'[\x00-\x1f\x7f]').hasMatch(next)) return '/';
  final uri = Uri.tryParse(next);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return '/';
  return next;
}

/// Lokasi layar masuk yang kembali ke [next] sesudah berhasil.
String signInLocation(String next) => Uri(path: '/masuk', queryParameters: {'next': next}).toString();
