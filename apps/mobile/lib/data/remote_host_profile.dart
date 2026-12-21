class RemoteHostProfile {
  const RemoteHostProfile({
    required this.id,
    required this.label,
    required this.host,
    required this.sshPort,
    required this.username,
    required this.remoteApiPort,
    required this.publicKeyOpenSsh,
    required this.createdAt,
    this.knownHostKeyType,
    this.knownHostKeyFingerprint,
  });

  final String id;
  final String label;
  final String host;
  final int sshPort;
  final String username;
  final int remoteApiPort;
  final String publicKeyOpenSsh;
  final DateTime createdAt;
  final String? knownHostKeyType;
  final String? knownHostKeyFingerprint;

  String get displayName => label.trim().isEmpty ? '$username@$host' : label;

  bool get isTrusted => knownHostKeyFingerprint != null;

  RemoteHostProfile withKnownHostKey({
    required String type,
    required String fingerprint,
  }) {
    return RemoteHostProfile(
      id: id,
      label: label,
      host: host,
      sshPort: sshPort,
      username: username,
      remoteApiPort: remoteApiPort,
      publicKeyOpenSsh: publicKeyOpenSsh,
      createdAt: createdAt,
      knownHostKeyType: type,
      knownHostKeyFingerprint: fingerprint,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'host': host,
    'sshPort': sshPort,
    'username': username,
    'remoteApiPort': remoteApiPort,
    'publicKeyOpenSsh': publicKeyOpenSsh,
    'createdAt': createdAt.toUtc().toIso8601String(),
    if (knownHostKeyType != null) 'knownHostKeyType': knownHostKeyType,
    if (knownHostKeyFingerprint != null)
      'knownHostKeyFingerprint': knownHostKeyFingerprint,
  };

  factory RemoteHostProfile.fromJson(Map<String, dynamic> json) {
    return RemoteHostProfile(
      id: json['id'] as String,
      label: json['label'] as String? ?? '',
      host: json['host'] as String,
      sshPort: json['sshPort'] as int? ?? 22,
      username: json['username'] as String,
      remoteApiPort: json['remoteApiPort'] as int? ?? 17321,
      publicKeyOpenSsh: json['publicKeyOpenSsh'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      knownHostKeyType: json['knownHostKeyType'] as String?,
      knownHostKeyFingerprint: json['knownHostKeyFingerprint'] as String?,
    );
  }
}
