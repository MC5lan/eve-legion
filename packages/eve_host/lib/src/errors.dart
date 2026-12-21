class HostError implements Exception {
  const HostError(this.statusCode, this.code, this.message);

  final int statusCode;
  final String code;
  final String message;

  @override
  String toString() => 'HostError($statusCode $code): $message';
}
