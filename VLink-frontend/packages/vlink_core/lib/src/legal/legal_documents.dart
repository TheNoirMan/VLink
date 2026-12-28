/// Single source of truth for VLink legal documents shared across apps.
class LegalDocumentSection {
  const LegalDocumentSection(this.title, this.body);

  final String title;
  final String body;
}

class LegalDocuments {
  const LegalDocuments._();

  static const String effectiveDate = '5 January 2027';
  static const String operatorName = 'SkiiT Private Limited';
  static const String registrationNumber =
      '[TO FILL: CIN / GSTIN / registration number]';
  static const String registeredAddress = '[TO FILL: Registered office address]';
  static const String grievanceOfficer = '[TO FILL: Grievance Officer name]';
  static const String governingCity = 'Chennai, Tamil Nadu';
  static const String contactEmail = 'hello.skiit@gmail.com';

  static const List<LegalDocumentSection> termsSections = [
    LegalDocumentSection(
      '1. VLink\'s Role',
      'VLink connects vehicle owners ("Customers") with independent roadside mechanics and workshops ("Partners"). Partners are independent service providers, not employees or agents of $operatorName.\n\n'
          'VLink is not an emergency service. If anyone is injured or in danger, call 112.',
    ),
    LegalDocumentSection(
      '2. Eligibility & Accounts',
      'You must be at least 18 years old and provide accurate account details. You are responsible for keeping your sign-in credentials secure and for activity under your account.',
    ),
    LegalDocumentSection(
      '3. Service Requests, Pricing & Inspection Quotes',
      'Requests are sent to approved Partners within 10 km (broadcast_radius_km) and expire after 180 seconds (offer_expiry_seconds) if not accepted.\n\n'
          'Fixed-price services (such as Puncture repair): Partners set a price within the platform price band, shown before and at acceptance.\n\n'
          'Quote-after-inspection services (General repair, Battery problem, Towing, Battery jump-start, Fuel delivery, Minor adjustment): the Partner inspects the vehicle on site and submits an itemised quote for Customer approval before work starts. Extra items also require Customer approval.',
    ),
    LegalDocumentSection(
      '4. Confirm Window, Cancellations & Convenience Fees',
      'After a Partner accepts, there is a 60-second confirmation window (accept_window_seconds) during which the Customer can tap Confirm immediately or cancel; the Partner cannot start navigation until the Customer confirms or the 60-second window passes.\n\n'
          'Free cancellation: Customers may cancel free of charge at any time before the Partner\'s GPS-verified arrival (requested, accepted, and en_route states). Cancelling after a Partner accepts more than 3 times in a rolling 24-hour period (free_cancel_limit_per_day) temporarily blocks new requests.\n\n'
          'After-arrival fee: Cancelling after GPS-verified Partner arrival (arrived, inspecting, quoted), or rejecting an inspection quote after arrival (since waive_fee_on_quote_reject is currently 0), incurs a distance-based convenience fee: ₹20 base + ₹5/km of route distance, capped at ₹80 (cancel_fee_base, cancel_fee_per_km, cancel_fee_cap). Unpaid fees block new requests until paid or waived by an admin.\n\n'
          'If a Partner cancels after accepting, the request is re-broadcast to other nearby Partners and the Partner\'s cancellation count increases.',
    ),
    LegalDocumentSection(
      '5. Payments, Cash & Commission',
      'Customers may pay online via Razorpay or in cash directly to the Partner.\n\n'
          'For cash jobs, the Partner records the cash received and the Customer may declare the amount paid within 24 hours (cash_declaration_window_hours). Mismatches flag the job for admin review.\n\n'
          'VLink charges Partners a platform commission (commission_pct per service, or 10% default_commission_pct; 10% on collected cancellation fees via cancel_fee_commission_pct). Net online earnings are credited to the Partner\'s ledger for payout; cash-job commissions are deducted as negative ledger entries (new job offers pause if dues exceed ₹500, mechanic_dues_block_limit).',
    ),
    LegalDocumentSection(
      '6. Refunds & Payment Disputes',
      'Failed, duplicate, or overcharged online payments: Where an online Razorpay payment fails after debit, is duplicated, or exceeds the approved job amount, contact $contactEmail or open a Support ticket with the job reference. Verified duplicate or excess online charges are refunded to the original payment method within 5–7 business days.\n\n'
          'Cash disputes & service quality disputes: Cash amount mismatches and service complaints are reviewed by VLink admins using job records, quotes, GPS trails, and chat logs. [TO FILL: Cash/dispute refund rules & partial refund policy].',
    ),
    LegalDocumentSection(
      '7. Reviews & Acceptable Use',
      'Customers may submit a 1–5 rating and written review after a job; Partners may reply once. Admins may hide abusive, false, or unlawful reviews.\n\n'
          'Do not submit fake requests, harass users, evade platform fees, or tamper with the app.',
    ),
    LegalDocumentSection(
      '8. Disputes & Liability',
      'Support tickets and job problem reports can be submitted in-app or via $contactEmail.\n\n'
          '$operatorName does not guarantee Partner availability, arrival times, or uninterrupted service. To the extent permitted by law, liability for any job is limited to the amount paid through VLink for that job.\n\n'
          'Governed by the laws of India; courts at $governingCity have jurisdiction.',
    ),
  ];

  static const List<LegalDocumentSection> privacySections = [
    LegalDocumentSection(
      '1. Data We Collect',
      'Account & Profile: Full name, email address, phone number, profile avatar URL, account role (customer, mechanic, or admin), and block/deletion status.\n\n'
          'Vehicles: Vehicle type (bike or car), make, model, and registration number.\n\n'
          'Location:\n'
          '• Customers: Pickup coordinates and address while using the app to request help.\n'
          '• Partners: Shop coordinates and address, plus live GPS coordinates collected via a foreground service (with a persistent "VLink: you\'re online" notification) while online—including when the app is in the background—and saved every 20 seconds (location_save_interval_seconds) during an active job.\n\n'
          'Photos & Partner Documents: Breakdown issue photos (issue-photos private bucket), Partner verification documents (mechanic-documents private bucket: ID proof, license, shop proof), and Partner workshop photos (mechanic-photos).\n\n'
          'Job, Communication, Payment & Device Data: Requests, inspection quotes, job chat messages, support tickets/messages, ratings/reviews, Razorpay order/payment IDs, cash declarations, Partner UPI payout IDs, FCM push notification tokens, and crash telemetry (Sentry, when configured).',
    ),
    LegalDocumentSection(
      '2. Who Sees Your Data',
      'Customer ↔ Partner: During an active job (accepted through in_service), the assigned Customer and Partner see each other\'s name, job details, live Partner location, chat messages, and active-job phone number (via the Call button). After a job completes or is cancelled, phone numbers are no longer exposed between parties.\n\n'
          'Customer Map: Approved Partners\' shop names and shop coordinates are visible to signed-in customers.\n\n'
          'Admins: Authorised VLink admins can access profiles, Partner documents (via short-lived signed URLs), jobs, payment mismatch flags, job chat messages (for dispute and safety moderation), and support threads.\n\n'
          'Third-Party Service Providers:\n'
          '• Supabase (authentication, PostgreSQL database, file storage, realtime messaging, edge functions)\n'
          '• Mapbox (maps, geocoding, directions/ETA, nearby fuel/EV search)\n'
          '• Razorpay (online payments and webhook verification)\n'
          '• Google / Firebase (Google Sign-In and FCM push notifications)\n'
          '• Sentry (error/crash diagnostics, when enabled)\n\n'
          'We do not sell your personal data.',
    ),
    LegalDocumentSection(
      '3. Retention & Account Deletion',
      'You can request account deletion in Settings → Delete account (blocked while any job, unpaid fee/balance, unresolved payment dispute, or pending/approved payout is open).\n\n'
          'Upon deletion, your profile PII (name, phone, email, avatar), unreferenced vehicles, push tokens, notifications, Partner documents/photos/rate cards, pickup coordinates, chat/support message text, review comments, and uploaded storage files are deleted or scrubbed, and your auth account is removed.\n\n'
          'Anonymised job totals, payment records, cancellation fees, ledger entries, and payout records are retained as required for accounting, tax, and dispute records.',
    ),
    LegalDocumentSection(
      '4. Your Rights & Grievance Contact',
      'You may update your profile or vehicle details in the app, delete your account, or contact $grievanceOfficer at $contactEmail.',
    ),
  ];
}
