import 'package:flutter/material.dart';

import '../../state/ledger_controller.dart';
import '../theme.dart';
import '../widgets/components.dart';
import '../widgets/crane_fab.dart';

class ThemePickerPage extends StatelessWidget {
  const ThemePickerPage({super.key, required this.controller});

  final LedgerController controller;

  static const _customSwatches = <({String label, int colorValue})>[
    (label: '海盐蓝', colorValue: 0xFF3E6B89),
    (label: '砖陶橙', colorValue: 0xFFB35C37),
    (label: '青瓷', colorValue: 0xFF3A7D74),
    (label: '珊瑚粉', colorValue: 0xFFB85A6F),
    (label: '芥末金', colorValue: 0xFF9A7B2C),
    (label: '烟蓝灰', colorValue: 0xFF54687B),
    (label: '红茶棕', colorValue: 0xFF6E4B3A),
    (label: '苔绿', colorValue: 0xFF5A7247),
    (label: '梅子紫', colorValue: 0xFF6B4C7A),
    (label: '铁灰', colorValue: 0xFF4A525A),
  ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        Theme.of(context);
        MediaQuery.platformBrightnessOf(context);
        final activeId = controller.themeColorId;
        final seedColor = Color(controller.customThemeSeed);
        final hsl = HSLColor.fromColor(seedColor);
        final hue = hsl.hue.clamp(0.0, 360.0);
        final sat = hsl.saturation.clamp(0.18, 0.70);

        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.paper,
            surfaceTintColor: Colors.transparent,
            title: Text(
              '主题配色',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
            children: [
              _LivePreviewCard(controller: controller),
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 10),
                child: Text(
                  '精选纸墨主题',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: appThemePresets.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.48,
                ),
                itemBuilder: (context, index) {
                  final preset = appThemePresets[index];
                  final selected = activeId == preset.id;
                  return _PresetTile(
                    preset: preset,
                    selected: selected,
                    onTap: () => controller.setThemeColor(preset.id),
                  );
                },
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 10),
                child: Row(
                  children: [
                    Text(
                      '小助手图标',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      assistantIconById(controller.assistantIconId).name,
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              SectionCard(
                padding: const EdgeInsets.all(14),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: assistantIconPresets.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.96,
                  ),
                  itemBuilder: (context, index) {
                    final item = assistantIconPresets[index];
                    final selected = controller.assistantIconId == item.id;
                    return InkWell(
                      key: Key('assistant-icon-${item.id}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => controller.setAssistantIcon(item.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.accentSoft
                              : AppColors.paper,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? AppColors.accent
                                : AppColors.line,
                            width: selected ? 1.5 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AssistantMark(
                              color: AppColors.accent,
                              size: 24,
                              iconId: item.id,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: selected
                                    ? AppColors.accent
                                    : AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 10),
                child: Row(
                  children: [
                    Text(
                      '自由取色',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const Spacer(),
                    if (activeId == 'custom')
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '使用中',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SectionCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '选一个色相，浅色与深色会同步推导出整套纸墨底色、卡片与主按钮。',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (var i = 0; i < _customSwatches.length; i++)
                          _CustomSwatchDot(
                            key: Key('custom-swatch-$i'),
                            color: Color(_customSwatches[i].colorValue),
                            label: _customSwatches[i].label,
                            selected:
                                activeId == 'custom' &&
                                controller.customThemeSeed ==
                                    _customSwatches[i].colorValue,
                            onTap: () => controller.setThemeColor(
                              'custom',
                              customSeed: _customSwatches[i].colorValue,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Text(
                          '色相',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${hue.round()}°',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 10,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        gradient: LinearGradient(
                          colors: [
                            for (var h = 0; h <= 360; h += 45)
                              HSLColor.fromAHSL(1.0, h % 360, sat, 0.48)
                                  .toColor(),
                          ],
                        ),
                      ),
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: AppColors.accent,
                        inactiveTrackColor: AppColors.line,
                        thumbColor: AppColors.accent,
                        overlayColor: AppColors.accent.withValues(alpha: 0.14),
                      ),
                      child: Slider(
                        key: const Key('custom-hue-slider'),
                        value: hue,
                        min: 0,
                        max: 360,
                        onChanged: (nextHue) {
                          final nextColor = HSLColor.fromAHSL(
                            1.0,
                            nextHue % 360,
                            sat,
                            0.42,
                          ).toColor();
                          controller.setThemeColor(
                            'custom',
                            customSeed: nextColor.toARGB32(),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '浓淡',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${(sat * 100).round()}%',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: AppColors.accent,
                        inactiveTrackColor: AppColors.line,
                        thumbColor: AppColors.accent,
                        overlayColor: AppColors.accent.withValues(alpha: 0.14),
                      ),
                      child: Slider(
                        key: const Key('custom-sat-slider'),
                        value: sat,
                        min: 0.18,
                        max: 0.70,
                        onChanged: (nextSat) {
                          final nextColor = HSLColor.fromAHSL(
                            1.0,
                            hue % 360,
                            nextSat,
                            0.42,
                          ).toColor();
                          controller.setThemeColor(
                            'custom',
                            customSeed: nextColor.toARGB32(),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LivePreviewCard extends StatelessWidget {
  const _LivePreviewCard({required this.controller});

  final LedgerController controller;

  @override
  Widget build(BuildContext context) {
    final modeLabel = AppColors.isDark ? '深色预览' : '浅色预览';
    return SectionCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                themeColorDisplayName(controller.themeColorId),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  modeLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
              ),
              const Spacer(),
              AssistantMark(
                color: AppColors.accent,
                size: 22,
                iconId: controller.assistantIconId,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '本月结余示例',
                      style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '¥3,480',
                      style: AppTheme.numeric(
                        size: 26,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.incomeSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '收入 +¥8,000',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.income,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '记一笔',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onPanel,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.expenseSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '支出 -¥4,520',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.expense,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(12),
                    topRight: Radius.circular(12),
                    bottomLeft: Radius.circular(12),
                    bottomRight: Radius.circular(3),
                  ),
                ),
                child: Text(
                  '午饭26',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.onPanel,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final AppThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activePalette = AppColors.isDark ? preset.dark : preset.light;
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('theme-preset-${preset.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.line,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 20,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: activePalette.lineStrong),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Row(
                      children: [
                        Expanded(
                          child: ColoredBox(color: activePalette.paper),
                        ),
                        Expanded(
                          child: ColoredBox(color: activePalette.accent),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: AppColors.accent,
                    ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    preset.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    preset.tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomSwatchDot extends StatelessWidget {
  const _CustomSwatchDot({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34,
          height: 34,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AppColors.ink : Colors.transparent,
              width: 1.8,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
            child: selected
                ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                : null,
          ),
        ),
      ),
    );
  }
}
