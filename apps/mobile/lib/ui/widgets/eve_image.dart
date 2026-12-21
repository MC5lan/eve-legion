import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/theme/app_theme.dart';

/// Loads an image from the official EVE Online image CDN and keeps a copy in
/// the app support directory so it is available offline on later launches.
///
/// EVE explicitly welcomes clients pointing directly at images.evetech.net.
/// Categories: `characters` (portrait), `corporations` (logo), `alliances`
/// (logo), `types` (icon, render, bp, bpc, relic).
class EveImage extends StatefulWidget {
  const EveImage({
    super.key,
    required this.category,
    required this.id,
    required this.variation,
    this.size = 64,
    this.width,
    this.height,
    this.borderRadius,
    this.fit = BoxFit.cover,
    this.fallback,
  });

  final String category;
  final String id;
  final String variation;
  final int size;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final BoxFit fit;
  final Widget? fallback;

  @override
  State<EveImage> createState() => _EveImageState();
}

class _EveImageState extends State<EveImage> {
  static final Map<String, File> _ready = <String, File>{};
  static final Set<String> _failed = <String>{};
  static Future<Directory>? _cacheDir;

  File? _file;
  bool _loading = false;
  bool _disposed = false;

  String get _name =>
      '${widget.category}_${widget.id}_${widget.variation}_${widget.size}.img';

  String get _url =>
      'https://images.evetech.net/${widget.category}/${widget.id}/${widget.variation}?size=${widget.size}';

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant EveImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category != widget.category ||
        oldWidget.id != widget.id ||
        oldWidget.variation != widget.variation ||
        oldWidget.size != widget.size) {
      _file = null;
      _resolve();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _resolve() async {
    if (widget.id.isEmpty) return;
    final name = _name;
    final cached = _ready[name];
    if (cached != null) {
      if (!_disposed) setState(() => _file = cached);
      return;
    }
    if (_failed.contains(name) || _loading) return;
    _loading = true;
    try {
      final dir = await (_cacheDir ??= _resolveCacheDir());
      final file = File(p.join(dir.path, name));
      if (await file.exists()) {
        _ready[name] = file;
        if (!_disposed) setState(() => _file = file);
        return;
      }
      final client = http.Client();
      try {
        final response = await client
            .get(
              Uri.parse(_url),
              headers: const {'User-Agent': 'EveLegion/0.1'},
            )
            .timeout(const Duration(seconds: 15));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          await file.writeAsBytes(response.bodyBytes, flush: true);
          _ready[name] = file;
          if (!_disposed) setState(() => _file = file);
        } else {
          _failed.add(name);
        }
      } finally {
        client.close();
      }
    } catch (_) {
      _failed.add(name);
    } finally {
      _loading = false;
    }
  }

  static Future<Directory> _resolveCacheDir() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'eve_legion', 'eve_images'));
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Widget build(BuildContext context) {
    Widget placeholder() {
      return widget.fallback ??
          Container(
            color: AppColors.surfaceHigh,
            alignment: Alignment.center,
            child: const Icon(
              Icons.image_outlined,
              size: 20,
              color: AppColors.textFaint,
            ),
          );
    }

    final file = _file;
    Widget child = file == null
        ? placeholder()
        : Image.file(
            file,
            fit: widget.fit,
            width: widget.width,
            height: widget.height,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) => placeholder(),
          );
    final radius = widget.borderRadius;
    if (radius != null) {
      child = ClipRRect(borderRadius: radius, child: child);
    }
    if (widget.width != null || widget.height != null) {
      child = SizedBox(
        width: widget.width,
        height: widget.height,
        child: child,
      );
    }
    return child;
  }
}

/// Convenience wrapper for EVE character portraits.
class EvePortrait extends StatelessWidget {
  const EvePortrait({
    super.key,
    required this.characterId,
    this.size = 40,
    this.borderRadius,
    this.fallback,
  });

  final String characterId;
  final double size;
  final BorderRadius? borderRadius;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    return EveImage(
      category: 'characters',
      id: characterId,
      variation: 'portrait',
      size: (size * 2).round().clamp(64, 256),
      width: size,
      height: size,
      borderRadius: borderRadius ?? BorderRadius.circular(size / 2),
      fallback: fallback,
    );
  }
}

/// Convenience wrapper for EVE type icons (ships, modules, items).
class EveTypeIcon extends StatelessWidget {
  const EveTypeIcon({
    super.key,
    required this.typeId,
    this.size = 40,
    this.isBlueprintCopy = false,
    this.isBlueprint = false,
    this.borderRadius,
    this.fallback,
  });

  final String typeId;
  final double size;
  final bool isBlueprintCopy;
  final bool isBlueprint;
  final BorderRadius? borderRadius;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final variation = isBlueprintCopy
        ? 'bpc'
        : isBlueprint
        ? 'bp'
        : 'icon';
    return EveImage(
      category: 'types',
      id: typeId,
      variation: variation,
      size: (size * 2).round().clamp(64, 256),
      width: size,
      height: size,
      fit: BoxFit.contain,
      borderRadius: borderRadius ?? BorderRadius.circular(size * 0.22),
      fallback: fallback,
    );
  }
}
