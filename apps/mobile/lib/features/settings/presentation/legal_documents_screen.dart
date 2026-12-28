import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

class LegalDocumentsScreen extends StatelessWidget {
  const LegalDocumentsScreen({super.key, required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final privacy = document == LegalDocument.privacy;
    final sections = privacy ? _privacySections : _termsSections;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: privacy ? 'Privacy Policy' : 'Terms of Service',
        subtitle: 'Effective date: 27 December 2026',
        onBack: () => context.pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: [
          StitchCard(
            backgroundColor: StitchColors.warningContainer,
            borderColor: StitchColors.warning,
            child: Text(
              'This document is a product draft and not legal advice. Replace bracketed details and have it reviewed by a lawyer before publishing.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: StitchColors.onWarningContainer,
              ),
            ),
          ),
          const SizedBox(height: StitchSpacing.lg),
          StitchCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < sections.length; i++) ...[
                  ExpansionTile(
                    initiallyExpanded: i == 0,
                    title: Text(
                      sections[i].$1,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      StitchSpacing.lg,
                      0,
                      StitchSpacing.lg,
                      StitchSpacing.lg,
                    ),
                    children: [
                      Text(
                        sections[i].$2,
                        style: Theme.of(context).textTheme.bodyMedium,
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
                  'SkiiT Private Limited\nEmail: hello.skiit@gmail.com\nComplaints are acknowledged within 24 hours and aimed to be resolved within 7 days.',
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

const _termsSections = <(String, String)>[
  (
    '1. What VLink does',
    'VLink connects customers who need vehicle help with independent mechanics and service shops. Mechanics are not employees or agents of SkiiT Private Limited. VLink is not an emergency service. If anyone is injured or in danger, call 112.',
  ),
  (
    '2. Accounts',
    'You must be 18 or older and provide accurate account details. You are responsible for activity on your account.',
  ),
  (
    '3. Requests and prices',
    'Requests are sent to nearby mechanics. Fixed-price services show a price before the request. Other services may be quoted after inspection. Extra work needs customer approval.',
  ),
  (
    '4. Payments',
    'Customers may pay online through Razorpay or directly in cash. For cash payments, both parties record the amount. Mismatches may be investigated.',
  ),
  (
    '5. Cancellations and refunds',
    'A customer may cancel free within 1 minute after acceptance. After mechanic arrival, a distance-based convenience fee may apply. Failed, duplicate or wrongly charged online payments are refunded to the original method.',
  ),
  (
    '6. Terms for mechanics',
    'Mechanics must keep licences, documents, shop details and availability accurate; work safely; charge only agreed amounts; and use genuine or disclosed parts.',
  ),
  (
    '7. Acceptable use',
    'Do not harass others, make false requests or reviews, share unlawful content, avoid platform fees by deception, tamper with the app, or impersonate another person.',
  ),
  (
    '8. Reviews and photos',
    'You keep ownership of uploads and allow SkiiT Private Limited to store and display them to operate VLink. We may remove false, abusive or unlawful content.',
  ),
  (
    '9. Liability',
    'VLink does not guarantee mechanic availability, arrival estimates, or uninterrupted service. To the extent permitted by law, liability for a job is limited to the amount paid for that job.',
  ),
  (
    '10. Changes and disputes',
    'Important changes will be shown in the app. These terms follow Indian law.',
  ),
];

const _privacySections = <(String, String)>[
  (
    '1. What we collect and why',
    'We collect name, email, profile photo, phone number, vehicle details, precise location, shop details, verification documents, bank or UPI details, requests, chats, support messages, photos, reviews, payment references, device details, crash logs and security logs to create accounts, provide roadside assistance, verify partners, process payments, resolve disputes and prevent misuse.',
  ),
  (
    '2. Location',
    'Customer location is used while using the app. A mechanic location is used while online and shared with the customer during an accepted job. Turning location off may prevent requests and tracking from working properly.',
  ),
  (
    '3. Who sees your data',
    'The other party to a job sees relevant contact, location and job details. Customers see mechanic shop, rating and live location. Authorised admins and service providers such as Supabase, Google, Mapbox and Razorpay process data as needed. We do not sell personal data.',
  ),
  (
    '4. Consent and choices',
    'We ask for consent before collecting data. You may withdraw consent by contacting us, though some VLink features may stop working.',
  ),
  (
    '5. Retention',
    'Account details are kept until deletion. Payment and tax records are kept as required by law. Security logs are kept at least 1 year.',
  ),
  (
    '6. Security',
    'We use encrypted connections, access controls and role-based database rules. We will notify you of qualifying breaches as required by law.',
  ),
  (
    '7. Your rights',
    'You may request access, correction or erasure, withdraw consent, and raise a grievance through Profile or email.',
  ),
  (
    '8. Children',
    'VLink is for people aged 18 or older. If we learn that a child has an account, we will close it and erase the data unless law requires retention.',
  ),
];
