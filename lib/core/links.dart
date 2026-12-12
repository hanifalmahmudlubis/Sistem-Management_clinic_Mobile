import 'package:url_launcher/url_launcher.dart';

/// Pembuka tautan luar. Disuntik lewat Provider agar tes bisa memalsukannya.
typedef UrlOpener = Future<bool> Function(Uri uri);

Future<bool> defaultUrlOpener(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

Uri telUri(String phone) => Uri(scheme: 'tel', path: phone);

/// Peta OpenStreetMap (gratis, tanpa kunci API).
Uri mapUri(double lat, double lng) => Uri.parse(
  'https://www.openstreetmap.org/?mlat=$lat&mlon=$lng#map=17/$lat/$lng',
);

/// Tautan resmi untuk pemeriksaan admin. Keduanya dicek hidup (HTTP 200) pada 2026-12-10:
/// OSS RBA (perizinan berusaha nasional, tempat mencocokkan izin dan NIB) dan SatuSehat SDMK Kemenkes
/// (data tenaga kesehatan, tertaut dari situs Konsil Kesehatan Indonesia).
final Uri ossUri = Uri.parse('https://oss.go.id');
final Uri healthWorkforceUri = Uri.parse('https://satusehat.kemkes.go.id/sdmk');
