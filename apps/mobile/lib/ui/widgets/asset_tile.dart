import 'package:eve_client/eve_client.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import 'atoms.dart';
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

/// Shared asset row: real EVE type render/icon, name, location, flag and
/// estimated value. No placeholder graphics are drawn for missing images.
class AssetTile extends StatelessWidget {
  const AssetTile({
    super.key,
    required this.asset,
    required this.hangarNames,
    this.showSystem = true,
  });

  final HostAsset asset;
  final Map<int, String> hangarNames;
  final bool showSystem;

  @override
  Widget build(BuildContext context) {
    final typeName = asset.typeName?.trim().isNotEmpty == true
        ? asset.typeName!
        : trf('类型 #{0}', [asset.typeId]);
    final locationName = asset.locationName?.trim().isNotEmpty == true
        ? asset.locationName!
        : _fallbackLocation(asset);
    final systemName = asset.systemName?.trim();
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line, width: 0.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.hairline),
            ),
            padding: const EdgeInsets.all(2),
            child: EveTypeIcon(
              typeId: asset.typeId,
              size: 44,
              isBlueprintCopy: asset.isBlueprintCopy == true,
              preferRender: true,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        typeName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.15,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '×${asset.quantity}',
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(
                      Icons.place_outlined,
                      size: 13,
                      color: AppColors.textFaint,
                    ),
                    const SizedBox(width: 3),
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
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _flagLabel(asset.locationFlag, hangarNames),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (asset.estimatedValue != null)
                      Text(
                        formatIsk(asset.estimatedValue!.toString()),
                        style: const TextStyle(
                          color: AppColors.amber,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                if (asset.isBlueprintCopy == true || asset.isSingleton) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      if (asset.isBlueprintCopy == true)
                        Pill(label: tr('蓝图拷贝'), color: AppColors.amber),
                      if (asset.isSingleton)
                        Pill(label: tr('唯一物品'), color: AppColors.secondary),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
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
