import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

class LegalDocumentsScreen extends StatelessWidget {
  const LegalDocumentsScreen({super.key, required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final privacy = document == LegalDocument.privacy;
    final sections = privacy
        ? LegalDocuments.privacySections
        : LegalDocuments.termsSections;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: privacy ? 'Privacy Policy' : 'Terms of Service',
        subtitle: 'Effective date: ${LegalDocuments.effectiveDate}',
        onBack: () => context.pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          StitchCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < sections.length; i++) ...[
                  ExpansionTile(
                    initiallyExpanded: i == 0,
                    title: Text(
                      sections[i].title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      StitchSpacing.lg,
                      0,
                      StitchSpacing.lg,
                      StitchSpacing.lg,
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          sections[i].body,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  if (i < sections.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          StitchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Company and grievance contact',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: StitchSpacing.sm),
                Text(
                  '${LegalDocuments.operatorName}\n'
                  'Registration: ${LegalDocuments.registrationNumber}\n'
                  'Address: ${LegalDocuments.registeredAddress}\n'
                  'Grievance Officer: ${LegalDocuments.grievanceOfficer}\n'
                  'Email: ${LegalDocuments.contactEmail}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum LegalDocument { terms, privacy }
