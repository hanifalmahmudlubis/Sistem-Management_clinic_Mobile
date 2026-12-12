enum Role { user, clinic, doctor, admin }

extension RoleX on Role {
  /// Peran mitra hanya berlaku penuh bila sesi lolos password + authenticator.
  bool get isPartner => this != Role.user;
}

Role _parseRole(Object? v) {
  for (final r in Role.values) {
    if (r.name == v) return r;
  }
  // Peran tak dikenal diperlakukan sebagai hak terendah.
  return Role.user;
}

/// Baris `profiles` milik pengguna yang sedang masuk.
class Account {
  final String id;
  final Role role;
  final String? fullName;
  final String? phone;
  final DateTime? consentAt;

  const Account({required this.id, required this.role, this.fullName, this.phone, this.consentAt});

  factory Account.fromRow(Map<String, dynamic> row) => Account(
    id: row['id'] as String,
    role: _parseRole(row['role']),
    fullName: row['full_name'] as String?,
    phone: row['phone'] as String?,
    consentAt: row['consent_at'] == null ? null : DateTime.parse(row['consent_at'] as String),
  );

  /// Profil lengkap = sudah memberi persetujuan dan mengisi nama + telepon.
  bool get isComplete => consentAt != null && (fullName?.isNotEmpty ?? false) && (phone?.isNotEmpty ?? false);
}
