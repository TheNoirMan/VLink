import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/main.dart' show localeProvider;

/// Language selection screen matching `Language.html` (English, Tamil, Telugu).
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
            ref.read(localeProvider.notifier).setLocale(Locale(_selectedCode));
            context.pop();
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          Text(
            'Choose the language for menus, job alerts, and receipts.',
            style: Theme.of(context).textTheme.bodyMedium,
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
          const SizedBox(height: StitchSpacing.md),
          _LanguageOptionCard(
            title: 'తెలుగు (Telugu)',
            subtitle: 'తెలుగు · చెన్నై & శ్రీపెరుంబుదూర్',
            selected: _selectedCode == 'te',
            onTap: () => setState(() => _selectedCode = 'te'),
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
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(StitchRadii.md),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(StitchSpacing.lg),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer
              : scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(StitchRadii.md),
          border: Border.all(
            color: selected ? scheme.onSurface : scheme.outlineVariant,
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
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
