import 'package:eve_client/eve_client.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/eve_catalog.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_html.dart';
import '../widgets/eve_image.dart';
import '../widgets/space_backdrop.dart';

/// Secondary window showing an EVE item's bundled title, image, description
/// (rendered from EVE's HTML-like markup) and optional holding details.
class ItemDetailScreen extends StatelessWidget {
  const ItemDetailScreen({
    super.key,
    required this.typeId,
    this.typeName,
    this.asset,
    this.locationName,
    this.transactionQuantity,
    this.transactionUnitPrice,
    this.transactionTotal,
  });

  final int typeId;
  final String? typeName;
  final HostAsset? asset;
  final String? locationName;
  final int? transactionQuantity;
  final double? transactionUnitPrice;
  final double? transactionTotal;

  @override
  Widget build(BuildContext context) {
    final catalog = EveCatalog.instance;
    final title = catalog.displayName(
      typeId,
      fallback: typeName ?? asset?.typeName,
    );
    final group = catalog.groupName(typeId);
    final category = catalog.categoryName(typeId);
    final description = catalog.description(typeId);
    final isBlueprintCopy = asset?.isBlueprintCopy == true;

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: tr('返回'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        tr('物品详情'),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    GlassPanel(
                      padding: const EdgeInsets.all(16),
                      radius: 24,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceLow,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: AppColors.hairline),
                                ),
                                child: EveTypeIcon(
                                  typeId: '$typeId',
                                  size: 84,
                                  isBlueprintCopy: isBlueprintCopy,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    EveHtmlText(
                                      title,
                                      style: const TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.4,
                                        height: 1.25,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      [?category, ?group].join(' · '),
                                      style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 5,
                                      runSpacing: 5,
                                      children: [
                                        if (isBlueprintCopy)
                                          Pill(
                                            label: tr('蓝图拷贝'),
                                            color: AppColors.amber,
                                          ),
                                        if (asset?.isSingleton == true)
                                          Pill(
                                            label: tr('唯一物品'),
                                            color: AppColors.secondary,
                                          ),
                                        if (asset != null)
                                          Pill(
                                            label: '×${asset!.quantity}',
                                            color: AppColors.accent,
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (asset != null) ...[
                            const Divider(height: 26),
                            Row(
                              children: [
                                Expanded(
                                  child: _DetailMetric(
                                    label: tr('数量'),
                                    value: '${asset!.quantity}',
                                  ),
                                ),
                                if (asset!.estimatedValue != null) ...[
                                  Container(
                                    width: 0.8,
                                    height: 30,
                                    color: AppColors.hairline,
                                  ),
                                  Expanded(
                                    child: _DetailMetric(
                                      label: tr('估值'),
                                      value: formatIsk(
                                        asset!.estimatedValue!.toString(),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (locationName != null &&
                                locationName!.trim().isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.place_outlined,
                                    size: 15,
                                    color: AppColors.textFaint,
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      locationName!,
                                      style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                          if (transactionQuantity != null) ...[
                            const Divider(height: 26),
                            Row(
                              children: [
                                Expanded(
                                  child: _DetailMetric(
                                    label: tr('数量'),
                                    value: '$transactionQuantity',
                                  ),
                                ),
                                if (transactionUnitPrice != null) ...[
                                  Container(
                                    width: 0.8,
                                    height: 30,
                                    color: AppColors.hairline,
                                  ),
                                  Expanded(
                                    child: _DetailMetric(
                                      label: tr('单价'),
                                      value: formatIsk(
                                        transactionUnitPrice!.toString(),
                                      ),
                                    ),
                                  ),
                                ],
                                if (transactionTotal != null) ...[
                                  Container(
                                    width: 0.8,
                                    height: 30,
                                    color: AppColors.hairline,
                                  ),
                                  Expanded(
                                    child: _DetailMetric(
                                      label: tr('交易总额'),
                                      value: formatIsk(
                                        transactionTotal!.toString(),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassPanel(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      radius: 24,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.article_outlined,
                                size: 16,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                tr('物品描述'),
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (description != null && description.isNotEmpty)
                            EveHtmlText(
                              description,
                              onShowInfo: (id) {
                                HapticFeedback.selectionClick();
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        ItemDetailScreen(typeId: id),
                                  ),
                                );
                              },
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.55,
                                color: AppColors.text,
                              ),
                            )
                          else
                            Text(
                              tr('暂无物品描述。'),
                              style: const TextStyle(
                                color: AppColors.textFaint,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailMetric extends StatelessWidget {
  const _DetailMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
