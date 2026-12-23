import 'package:web/web.dart' as web;

/// Returns the href of the Flutter `<base>` element (for example `/` on a
/// server root deployment or `/eve-legion/` on GitHub Pages). All static
/// config and bundled binary assets are resolved against it so the same Web
/// build works from a project sub-path.
String webBaseHref() {
  try {
    final base = web.document.querySelector('base');
    final href = base?.getAttribute('href')?.trim();
    if (href != null && href.isNotEmpty) return href;
  } on Object {
    // Fall back below.
  }
  return '/';
}

Uri webAssetUri(String relative) =>
    Uri.base.resolve(webBaseHref()).resolve(relative);
