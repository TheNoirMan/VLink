import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/main.dart' show localeProvider;

/// Language selection screen matching `Language.html`.
class LanguageScreen extends ConsumerStatefulWidget {
  const LanguageScreen({super.key});

  @override
  ConsumerState<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends ConsumerState<LanguageScreen> {
  late String _selectedCode;

  @override
  void initState() {
    super.initState();
    _selectedCode = ref.read(localeProvider).languageCode;
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Language',
        onBack: () => context.pop(),
      ),
      bottomBar: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchButton(
          label: 'Save language',
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: () {
            final current = ref.read(localeProvider).languageCode;
            if (current != _selectedCode) {
              ref.read(localeProvider.notifier).toggle();
            }
            context.pop();
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          Text(
            'Choose the language for menus, job alerts, and receipts.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: StitchColors.onSurfaceMuted,
                ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          _LanguageOptionCard(
            title: 'English',
            subtitle: 'Default · Chennai & Sriperumbudur',
            selected: _selectedCode == 'en',
            onTap: () => setState(() => _selectedCode = 'en'),
          ),
          const SizedBox(height: StitchSpacing.md),
          _LanguageOptionCard(
            title: 'தமிழ் (Tamil)',
            subtitle: 'தமிழ் · சென்னை & ஸ்ரீபெரும்புதூர்',
            selected: _selectedCode == 'ta',
            onTap: () => setState(() => _selectedCode = 'ta'),
          ),
        ],
      ),
    );
  }
}

class _LanguageOptionCard extends StatelessWidget {
  const _LanguageOptionCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(StitchRadii.md),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(StitchSpacing.lg),
        decoration: BoxDecoration(
          color: selected ? StitchColors.primaryContainer : StitchColors.card,
          borderRadius: BorderRadius.circular(StitchRadii.md),
          border: Border.all(
            color:
                selected ? StitchColors.onSurface : StitchColors.outlineVariant,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: StitchSpacing.xs),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: StitchColors.onSurfaceMuted,
                        ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected
                  ? StitchColors.onSurface
                  : StitchColors.onSurfaceMuted,
            ),
          ],
        ),
      ),
    );
  }
}
