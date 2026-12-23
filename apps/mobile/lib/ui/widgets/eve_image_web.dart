import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/eve_catalog.dart';
import '../../core/theme/app_theme.dart';
import 'ios_widgets.dart';

String _remoteUrl({
  required String category,
  required String id,
  required String variation,
  required int size,
  required bool preferRender,
  required bool blueprintCopy,
  required bool blueprint,
}) {
  switch (category) {
    case 'characters':
      return 'https://images.evetech.net/characters/$id/portrait?size=$size';
    case 'corporations':
      return 'https://images.evetech.net/corporations/$id/logo?size=$size';
    case 'types':
      if (blueprintCopy) {
        return 'https://images.evetech.net/types/$id/bpc?size=$size';
      }
      if (blueprint) {
        return 'https://images.evetech.net/types/$id/bp?size=$size';
      }
      if (preferRender && variation != 'icon') {
        return 'https://images.evetech.net/types/$id/render?size=$size';
      }
      return 'https://images.evetech.net/types/$id/icon?size=$size';
  }
  return '';
}

/// Web image loader for dynamic EVE images (character portraits and
/// corporation logos). Item thumbnails use [EveTypeIcon] + the bundled
/// catalog and never hit the network for known types.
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
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    final width = widget.width ?? widget.size.toDouble();
    final height = widget.height ?? widget.size.toDouble();
    final radius =
        widget.borderRadius ?? BorderRadius.circular(widget.size * 0.24);
    final url = _remoteUrl(
      category: widget.category,
      id: widget.id,
      variation: widget.variation,
      size: widget.size,
      preferRender: widget.preferRender,
      blueprintCopy: widget.blueprintCopy,
      blueprint: widget.blueprint,
    );
    if (widget.id.isEmpty || url.isEmpty) {
      return _retryTile(width, height, radius);
    }
    return ClipRRect(
      borderRadius: radius,
      child: Image.network(
        url,
        key: ValueKey<String>('$url#$_attempt'),
        width: width,
        height: height,
        fit: widget.fit,
        filterQuality: FilterQuality.medium,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return SkeletonBox(width: width, height: height, radius: 10);
        },
        errorBuilder: (context, error, stack) =>
            _retryTile(width, height, radius),
      ),
    );
  }

  Widget _retryTile(double width, double height, BorderRadius radius) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _attempt++),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF2F2F7),
          borderRadius: radius,
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.refresh_rounded,
          size: 17,
          color: Color(0xFFA1A1A6),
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

/// Real EVE type image. Reads the bundled WebP thumbnail through the offline
/// catalog; known types without a bundled image show a neutral category tile
/// without hitting the image CDN.
class EveTypeIcon extends StatefulWidget {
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
  State<EveTypeIcon> createState() => _EveTypeIconState();
}

class _EveTypeIconState extends State<EveTypeIcon> {
  Uint8List? _bytes;
  bool _checked = false;
  bool _knownWithoutThumb = false;
  bool _networkFallback = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant EveTypeIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.typeId != widget.typeId) {
      _bytes = null;
      _checked = false;
      _knownWithoutThumb = false;
      _networkFallback = false;
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final id = int.tryParse(widget.typeId);
    Uint8List? bytes;
    var knownWithoutThumb = false;
    var networkFallback = false;
    if (id != null) {
      if (!EveCatalog.instance.loaded) {
        try {
          await EveCatalog.instance.load();
        } on Object {
          // Catalog unavailable: fall through to the online loader.
        }
      }
      if (!mounted || generation != _generation) return;
      if (EveCatalog.instance.loaded) {
        final info = EveCatalog.instance.info(id);
        if (info == null) {
          networkFallback = true;
        } else if (!info.hasThumb) {
          knownWithoutThumb = true;
        } else {
          bytes = await EveCatalog.instance.thumbBytes(id);
          if (!mounted || generation != _generation) return;
        }
      } else {
        networkFallback = true;
      }
    } else {
      networkFallback = true;
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _bytes = bytes;
      _checked = true;
      _knownWithoutThumb = knownWithoutThumb;
      _networkFallback = networkFallback && bytes == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final radius = widget.borderRadius ?? BorderRadius.circular(size * 0.24);
    if (!_checked) {
      return SkeletonBox(width: size, height: size, radius: radius.topLeft.x);
    }
    final bytes = _bytes;
    if (bytes != null) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: widget.fit,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (context, error, stack) => _retryTile(size, radius),
        ),
      );
    }
    if (_knownWithoutThumb) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.surfaceLow,
          borderRadius: radius,
          border: Border.all(color: AppColors.hairline),
        ),
        child: Icon(
          Icons.category_outlined,
          size: size * 0.48,
          color: AppColors.textFaint,
        ),
      );
    }
    if (_networkFallback) {
      return EveImage(
        category: 'types',
        id: widget.typeId,
        variation: 'auto',
        size: (size * 2).round().clamp(64, 256),
        width: size,
        height: size,
        fit: widget.fit,
        preferRender: widget.preferRender,
        blueprintCopy: widget.isBlueprintCopy,
        blueprint: widget.isBlueprint,
        borderRadius: radius,
      );
    }
    return _retryTile(size, radius);
  }

  Widget _retryTile(double size, BorderRadius radius) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() {
          _bytes = null;
          _checked = false;
          _knownWithoutThumb = false;
          _networkFallback = false;
        });
        _load();
      },
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.surfaceLow,
          borderRadius: radius,
          border: Border.all(color: AppColors.hairline),
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.refresh_rounded,
          size: size * 0.46,
          color: AppColors.textFaint,
        ),
      ),
    );
  }
}
