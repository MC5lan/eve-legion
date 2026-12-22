import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../l10n/l10n.dart';
import 'ios_widgets.dart';

/// Loads a real image from the official EVE Online image service and caches it
/// in the app support directory. There are no letter/icon placeholders: while
/// loading a shimmering skeleton is shown, and on failure a small retry button
/// re-attempts the request.
///
/// For `types`, pass `variation: 'auto'`. The widget reads the available
/// variations from `images.evetech.net/types/{id}` and prefers `render` (ship
/// and structure thumbnails), then blueprint variations, then `icon`.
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
    this.preferRender = false,
    this.blueprintCopy = false,
    this.blueprint = false,
    this.fallbackLabel,
  });

  final String category;
  final String id;
  final String variation;
  final int size;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final BoxFit fit;
  final bool preferRender;
  final bool blueprintCopy;
  final bool blueprint;
  final String? fallbackLabel;

  @override
  State<EveImage> createState() => _EveImageState();
}

class _EveImageState extends State<EveImage> {
  static final Map<String, File> _ready = <String, File>{};
  static final Set<String> _failed = <String>{};
  static Future<Directory>? _cacheDir;

  File? _file;
  bool _error = false;
  bool _loading = false;
  bool _disposed = false;
  int _generation = 0;

  String get _resolutionKey =>
      '${widget.category}_${widget.id}_${widget.variation}_'
      '${widget.size}_${widget.preferRender}_${widget.blueprintCopy}_'
      '${widget.blueprint}';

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
        oldWidget.size != widget.size ||
        oldWidget.preferRender != widget.preferRender ||
        oldWidget.blueprintCopy != widget.blueprintCopy ||
        oldWidget.blueprint != widget.blueprint) {
      _file = null;
      _error = false;
      _resolve();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _resolve() async {
    if (widget.id.isEmpty) {
      if (!_disposed) setState(() => _error = true);
      return;
    }
    final generation = ++_generation;
    final key = _resolutionKey;
    final cachedFile = _ready[key];
    if (cachedFile != null) {
      if (!_disposed) {
        setState(() {
          _file = cachedFile;
          _error = false;
          _loading = false;
        });
      }
      return;
    }
    if (_failed.contains(key) || _loading) {
      if (_failed.contains(key) && mounted) setState(() => _error = true);
      return;
    }
    _loading = true;
    _failed.remove(key);
    if (mounted) {
      setState(() => _error = false);
    }
    try {
      final dir = await (_cacheDir ??= _resolveCacheDir());
      final variation = await _planVariation(dir);
      if (variation == null) {
        _failed.add(key);
        if (!_disposed && generation == _generation) {
          setState(() {
            _error = true;
            _loading = false;
          });
        }
        return;
      }
      final safeCategory = widget.category.replaceAll(
        RegExp(r'[^a-zA-Z0-9_]'),
        '_',
      );
      final safeVariation = variation.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
      final file = File(
        p.join(
          dir.path,
          'eve_${safeCategory}_${widget.id}_${safeVariation}_${widget.size}.img',
        ),
      );
      if (await file.exists()) {
        _ready[key] = file;
        if (!_disposed && generation == _generation) {
          setState(() {
            _file = file;
            _error = false;
            _loading = false;
          });
        }
        return;
      }
      final client = http.Client();
      try {
        final url =
            'https://images.evetech.net/${widget.category}/${widget.id}/'
            '$variation?size=${widget.size}';
        final response = await client
            .get(Uri.parse(url), headers: const {'User-Agent': 'EveLegion/0.2'})
            .timeout(const Duration(seconds: 18));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          final tmp = File('${file.path}.part');
          await tmp.writeAsBytes(response.bodyBytes, flush: true);
          await tmp.rename(file.path);
          _ready[key] = file;
          if (!_disposed && generation == _generation) {
            setState(() {
              _file = file;
              _error = false;
              _loading = false;
            });
          }
        } else {
          _failed.add(key);
          if (!_disposed && generation == _generation) {
            setState(() {
              _error = true;
              _loading = false;
            });
          }
        }
      } finally {
        client.close();
      }
    } catch (_) {
      _failed.add(key);
      if (!_disposed && generation == _generation) {
        setState(() {
          _error = true;
          _loading = false;
        });
      }
    } finally {
      _loading = false;
      if (!_disposed && generation == _generation && _file == null && !_error) {
        setState(() {});
      }
    }
  }

  Future<String?> _planVariation(Directory dir) async {
    if (widget.category != 'types' || widget.variation != 'auto') {
      return widget.variation;
    }
    final available = await _typeVariations(dir);
    final preferred = <String>[
      if (widget.blueprintCopy) 'bpc',
      if (widget.blueprint) 'bp',
      if (widget.preferRender) 'render',
      'icon',
      'render',
      'bpc',
      'bp',
      'relic',
    ];
    if (available != null && available.isNotEmpty) {
      for (final candidate in preferred) {
        if (available.contains(candidate)) return candidate;
      }
      return available.first;
    }
    // Offline without variation metadata: try the most likely variation. The
    // image request itself will show the retry state if it is unavailable.
    if (widget.blueprintCopy) return 'bpc';
    if (widget.blueprint) return 'bp';
    return widget.preferRender ? 'render' : 'icon';
  }

  Future<List<String>?> _typeVariations(Directory dir) async {
    final cache = File(p.join(dir.path, 'variations_${widget.id}.json'));
    try {
      if (await cache.exists()) {
        final decoded = jsonDecode(await cache.readAsString());
        if (decoded is List) {
          return decoded.whereType<String>().toList(growable: false);
        }
      }
    } catch (_) {
      // Fall through to fetch.
    }
    final client = http.Client();
    try {
      final response = await client
          .get(
            Uri.parse('https://images.evetech.net/types/${widget.id}'),
            headers: const {'User-Agent': 'EveLegion/0.2'},
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return null;
      final values = decoded.whereType<String>().toList(growable: false);
      if (values.isNotEmpty) {
        await cache.writeAsString(response.body, flush: true);
      }
      return values;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  static Future<Directory> _resolveCacheDir() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'eve_legion', 'eve_images'));
    await dir.create(recursive: true);
    return dir;
  }

  void _retry() {
    _failed.remove(_resolutionKey);
    if (!mounted) return;
    setState(() {
      _error = false;
      _file = null;
    });
    _resolve();
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width;
    final height = widget.height;
    final radius =
        widget.borderRadius ??
        BorderRadius.circular((width ?? widget.size.toDouble()) * 0.12);

    Widget content;
    final file = _file;
    if (file != null && !_error) {
      content = Image.file(
        file,
        width: width,
        height: height,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => _retryTile(),
      );
    } else if (_error) {
      content = _retryTile();
    } else {
      content = SkeletonBox(
        width: width,
        height: height,
        radius: radius.topLeft.x,
      );
    }

    Widget result = ClipRRect(borderRadius: radius, child: content);
    if (width != null || height != null) {
      result = SizedBox(width: width, height: height, child: result);
    }
    return Semantics(label: widget.fallbackLabel, image: true, child: result);
  }

  Widget _retryTile() {
    final width = widget.width ?? widget.size.toDouble();
    final height = widget.height ?? widget.size.toDouble();
    return Tooltip(
      message: tr('重新加载'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _retry,
        child: Container(
          width: width,
          height: height,
          color: const Color(0xFFF2F2F7),
          alignment: Alignment.center,
          child: const Icon(
            Icons.refresh_rounded,
            size: 17,
            color: Color(0xFFA1A1A6),
          ),
        ),
      ),
    );
  }
}

/// Real EVE character portrait.
class EvePortrait extends StatelessWidget {
  const EvePortrait({
    super.key,
    required this.characterId,
    this.size = 40,
    this.borderRadius,
  });

  final String characterId;
  final double size;
  final BorderRadius? borderRadius;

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
      fallbackLabel: characterId,
    );
  }
}

/// Real EVE type image: ship/structure render when available, otherwise the
/// official type icon (blueprint images for BPs/BPCs).
class EveTypeIcon extends StatelessWidget {
  const EveTypeIcon({
    super.key,
    required this.typeId,
    this.size = 40,
    this.isBlueprintCopy = false,
    this.isBlueprint = false,
    this.preferRender = true,
    this.borderRadius,
    this.fit = BoxFit.contain,
  });

  final String typeId;
  final double size;
  final bool isBlueprintCopy;
  final bool isBlueprint;
  final bool preferRender;
  final BorderRadius? borderRadius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return EveImage(
      category: 'types',
      id: typeId,
      variation: 'auto',
      size: (size * 2).round().clamp(64, 256),
      width: size,
      height: size,
      fit: fit,
      preferRender: preferRender,
      blueprintCopy: isBlueprintCopy,
      blueprint: isBlueprint,
      borderRadius: borderRadius ?? BorderRadius.circular(size * 0.24),
    );
  }
}
