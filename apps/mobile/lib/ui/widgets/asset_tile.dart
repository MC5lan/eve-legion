import 'package:eve_client/eve_client.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/eve_catalog.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import 'eve_image.dart';

String assetLocationKind(String? category) => switch (category) {
  'station' => tr('办公室'),
  'structure' => tr('建筑'),
  'solar_system' => tr('太空'),
  'item' => tr('舰船与容器'),
  _ => tr('其他位置'),
};

String assetLocationDisplayName(
  String locationId,
  String? locationName, {
  String? fallbackSystem,
}) {
  final name = locationName?.trim() ?? '';
  if (name.isNotEmpty) return name;
  if (fallbackSystem != null && fallbackSystem.trim().isNotEmpty) {
    return fallbackSystem.trim();
  }
  return trf('位置 #{0}', [locationId]);
}

/// Shared compact asset row used in paginated asset windows. The thumbnail is
/// the bundled official EVE image, never a placeholder or runtime CDN call for
/// known item types.
class AssetTile extends StatelessWidget {
  const AssetTile({
    super.key,
    required this.asset,
    required this.hangarNames,
    this.showSystem = true,
    this.onTap,
  });

  final HostAsset asset;
  final Map<int, String> hangarNames;
  final bool showSystem;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final typeName = EveCatalog.instance.displayName(
      int.tryParse(asset.typeId) ?? 0,
      fallback: asset.typeName,
      prefix: tr('类型'),
    );
    final locationName = asset.locationName?.trim().isNotEmpty == true
        ? asset.locationName!
        : _fallbackLocation(asset);
    final systemName = asset.systemName?.trim();
    final flags = <String>[
      _flagLabel(asset.locationFlag, hangarNames),
      if (asset.isBlueprintCopy == true) tr('蓝图拷贝'),
      if (asset.isSingleton) tr('唯一物品'),
    ];

    final content = Container(
      height: 68,
      padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line, width: 0.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x07000000),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceLow,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: AppColors.hairline),
            ),
            padding: const EdgeInsets.all(2),
            child: EveTypeIcon(
              typeId: asset.typeId,
              size: 40,
              isBlueprintCopy: asset.isBlueprintCopy == true,
              preferRender: true,
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        typeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.15,
                          height: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '×${asset.quantity}',
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(
                      Icons.place_outlined,
                      size: 12,
                      color: AppColors.textFaint,
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Text(
                        showSystem &&
                                systemName != null &&
                                systemName.isNotEmpty
                            ? '$locationName · $systemName'
                            : locationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        flags.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    if (asset.estimatedValue != null)
                      Text(
                        formatIsk(asset.estimatedValue!.toString()),
                        style: const TextStyle(
                          color: AppColors.amber,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (onTap != null)
            const Padding(
              padding: EdgeInsets.only(left: 2),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 17,
                color: AppColors.textFaint,
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: content,
    );
  }

  static String _fallbackLocation(HostAsset asset) {
    return switch (asset.locationCategory) {
      'structure' => trf('建筑 #{0}', [asset.locationId]),
      'station' => trf('空间站 #{0}', [asset.locationId]),
      'solar_system' => trf('星系 #{0}', [asset.locationId]),
      'item' => trf('物品位置 #{0}', [asset.locationId]),
      _ => trf('位置 #{0}', [asset.locationId]),
    };
  }

  static String _flagLabel(String flag, Map<int, String> hangarNames) {
    final match = RegExp(r'^CorpSAG(\d+)$').firstMatch(flag);
    if (match != null) {
      final division = int.tryParse(match.group(1)!);
      final name = division == null ? null : hangarNames[division];
      if (name != null) {
        return trf('军团机库分栏 {0} · {1}', [division, name]);
      }
    }
    return locationFlagLabel(flag);
  }
}
