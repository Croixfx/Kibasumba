/// A click-to-log-in test account offered by a development backend.
class DevUser {
  final String key;
  final String label;
  final String role;
  final String phoneNumber;

  const DevUser({
    required this.key,
    required this.label,
    required this.role,
    required this.phoneNumber,
  });

  factory DevUser.fromJson(Map<String, dynamic> json) => DevUser(
    key: json['key'] as String,
    label: json['label'] as String,
    role: json['role'] as String,
    phoneNumber: json['phone_number'] as String,
  );
}
