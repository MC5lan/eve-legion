/// SSH connection errors shared by the IO SSH transport and the web stub.
class SshHostKeyUnknownException implements Exception {
  const SshHostKeyUnknownException({
    required this.keyType,
    required this.fingerprint,
  });

  final String keyType;
  final String fingerprint;

  @override
  String toString() => 'SshHostKeyUnknownException: $keyType $fingerprint';
}

class SshHostKeyMismatchException implements Exception {
  const SshHostKeyMismatchException({
    required this.keyType,
    required this.expectedFingerprint,
    required this.actualFingerprint,
  });

  final String keyType;
  final String expectedFingerprint;
  final String actualFingerprint;

  @override
  String toString() => 'SshHostKeyMismatchException: $actualFingerprint';
}

class SshConnectionException implements Exception {
  const SshConnectionException(this.message);

  final String message;

  @override
  String toString() => 'SshConnectionException: $message';
}
