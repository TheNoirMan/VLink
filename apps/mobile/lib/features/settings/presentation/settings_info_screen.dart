import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

class SettingsInfoScreen extends StatelessWidget {
  const SettingsInfoScreen({
    super.key,
    required this.title,
    required this.sections,
  });

  final String title;
  final List<SettingsInfoSection> sections;

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: StitchStickyHeader(
        title: title,
        subtitle: 'VLink information and policies',
        onBack: () => context.pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          for (var i = 0; i < sections.length; i++) ...[
            Text(
              sections[i].title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: StitchSpacing.sm),
            StitchCard(
              child: Text(
                sections[i].body,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            if (i < sections.length - 1)
              const SizedBox(height: StitchSpacing.lg),
          ],
        ],
      ),
    );
  }
}

class SettingsInfoSection {
  const SettingsInfoSection(this.title, this.body);
  final String title;
  final String body;
}
