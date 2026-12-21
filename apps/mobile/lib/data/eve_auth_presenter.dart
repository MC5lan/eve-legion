/// Presents the EVE authorization page and returns its custom-scheme callback.
///
/// This interface stays free of Flutter imports so the PKCE service can be
/// tested without a Flutter runtime.
abstract interface class EveAuthPresenter {
  Future<String?> present(
    Uri authorizationUri, {
    required String callbackScheme,
  });
}
