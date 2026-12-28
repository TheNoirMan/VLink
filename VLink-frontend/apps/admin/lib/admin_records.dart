import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vlink_core/stitch_theme.dart';
import 'package:vlink_core/vlink_core.dart';

import 'admin_navigation.dart';

enum AdminRecordSection { mechanics, requests, customers, reviews }

/// Admin Records screen covering Mechanics (`Mechanics.html`), Requests (`Requests.html`),
/// Customers (`Customers.html`), and Reviews (`Reviews.html`).
class AdminRecords extends StatefulWidget {
  const AdminRecords({
    super.key,
    this.initialSection = AdminRecordSection.mechanics,
  });

  final AdminRecordSection initialSection;

  @override
  State<AdminRecords> createState() => _AdminRecordsState();
}

class _AdminRecordsState extends State<AdminRecords> {
  late AdminRecordSection _section;
  List<Map<String, dynamic>> mechanics = const [];
  List<Map<String, dynamic>> jobs = const [];
  List<Map<String, dynamic>> customers = const [];
  List<Map<String, dynamic>> reviews = const [];
  Map<String, dynamic>? _selectedMechanic;
  List<Map<String, dynamic>> _selectedDocs = const [];
  bool _loadingDocs = false;
  final TextEditingController _rejectReasonCtrl = TextEditingController();
  final TextEditingController _customerSearchCtrl = TextEditingController();
  String _mechStatusFilter = 'all';
  String _jobStatusFilter = 'all';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    load();
  }

  @override
  void didUpdateWidget(covariant AdminRecords oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      setState(() => _section = widget.initialSection);
    }
  }

  @override
  void dispose() {
    _rejectReasonCtrl.dispose();
    _customerSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final c = Supabase.instance.client;
      final results = await Future.wait([
        c
            .from('mechanics')
            .select('user_id,shop_name,status,experience_years,vehicle_types,shop_address')
            .order('created_at', ascending: false),
        c
            .from('jobs')
            .select('id,status,vehicle_type,pickup_address,final_amount,agreed_price,cancel_fee_amount,created_at')
            .order('created_at', ascending: false)
            .limit(50),
        c
            .from('profiles')
            .select('id,full_name,email,phone,is_blocked')
            .eq('role', 'customer')
            .order('created_at', ascending: false),
        c
            .from('reviews')
            .select('id,rating,comment,hidden,created_at,job_id')
            .order('created_at', ascending: false)
            .limit(50),
      ]);

      if (!mounted) return;
      final loadedMechs =
          results[0].map((e) => Map<String, dynamic>.from(e)).toList();
      setState(() {
        mechanics = loadedMechs;
        jobs = results[1].map((e) => Map<String, dynamic>.from(e)).toList();
        customers =
            results[2].map((e) => Map<String, dynamic>.from(e)).toList();
        reviews = results[3].map((e) => Map<String, dynamic>.from(e)).toList();
        _selectedMechanic =
            loadedMechs.isNotEmpty ? loadedMechs.first : null;
        loading = false;
      });
      if (loadedMechs.isNotEmpty) {
        await _loadMechanicDocs(
          loadedMechs.first['user_id']?.toString() ?? '',
        );
      }
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> mechanicStatus(String id, String status, {String? note}) async {
    if (status == 'rejected' && (note == null || note.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a rejection reason.')),
      );
      return;
    }
    await Supabase.instance.client.rpc<dynamic>(
      'admin_set_mechanic_status',
      params: {
        'p_mechanic_id': id,
        'p_status': status,
        'p_note': note?.trim(),
      },
    );
    _rejectReasonCtrl.clear();
    await load();
  }

  Future<void> blockCustomer(String id, bool blocked) async {
    await Supabase.instance.client.rpc<dynamic>(
      'admin_block_user',
      params: {'p_user_id': id, 'p_blocked': blocked, 'p_note': null},
    );
    await load();
  }

  Future<void> toggleReviewHidden(String id, bool hidden) async {
    await Supabase.instance.client
        .from('reviews')
        .update({'hidden': hidden})
        .eq('id', id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final (route, title, subtitle) = switch (_section) {
      AdminRecordSection.mechanics => (
          '/mechanics',
          'Mechanics',
          'Review workshops, verification status, and documents',
        ),
      AdminRecordSection.requests => (
          '/requests',
          'Requests',
          'Live and completed roadside assistance jobs',
        ),
      AdminRecordSection.customers => (
          '/customers',
          'Customers',
          'Registered riders and drivers',
        ),
      AdminRecordSection.reviews => (
          '/reviews',
          'Reviews',
          'Moderate customer reviews',
        ),
    };

    return AdminShell(
      currentRoute: route,
      title: title,
      subtitle: subtitle,
      headerActions: SegmentedButton<AdminRecordSection>(
        segments: const [
          ButtonSegment(
            value: AdminRecordSection.mechanics,
            label: Text('Mechanics'),
          ),
          ButtonSegment(
            value: AdminRecordSection.requests,
            label: Text('Requests'),
          ),
          ButtonSegment(
            value: AdminRecordSection.customers,
            label: Text('Customers'),
          ),
          ButtonSegment(
            value: AdminRecordSection.reviews,
            label: Text('Reviews'),
          ),
        ],
        selected: {_section},
        onSelectionChanged: (s) => setState(() => _section = s.first),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: switch (_section) {
                AdminRecordSection.mechanics => _buildMechanicsView(),
                AdminRecordSection.requests => _buildRequestsView(),
                AdminRecordSection.customers => _buildCustomersView(),
                AdminRecordSection.reviews => _buildReviewsView(),
              },
            ),
    );
  }

  Widget _buildMechanicsView() {
    final filtered = _mechStatusFilter == 'all'
        ? mechanics
        : mechanics
            .where((m) => m['status']?.toString() == _mechStatusFilter)
            .toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;
        final listPane = ListView(
          padding: const EdgeInsets.all(StitchSpacing.xl),
          children: [
            Wrap(
              spacing: StitchSpacing.sm,
              children: [
                for (final f in const ['all', 'pending', 'approved', 'rejected'])
                  ChoiceChip(
                    label: Text(f.toUpperCase()),
                    selected: _mechStatusFilter == f,
                    onSelected: (_) => setState(() => _mechStatusFilter = f),
                  ),
              ],
            ),
            const SizedBox(height: StitchSpacing.md),
            if (filtered.isEmpty)
              const AdminCard(child: Text('No mechanics match this filter.'))
            else
              AdminCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < filtered.length; i++) ...[
                      ListTile(
                        selected: _selectedMechanic?['user_id'] ==
                            filtered[i]['user_id'],
                        selectedTileColor: StitchColors.primaryContainer,
                        title: Text(
                          filtered[i]['shop_name'] ?? 'Unnamed shop',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        subtitle: Text(
                          '${filtered[i]['shop_address'] ?? 'No address'} · ${filtered[i]['experience_years'] ?? 0} yrs',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        trailing: AdminStatusBadge.forStatus(
                          filtered[i]['status']?.toString() ?? 'pending',
                        ),
                        onTap: () {
                          final mech = filtered[i];
                          setState(() => _selectedMechanic = mech);
                          _loadMechanicDocs(mech['user_id']?.toString() ?? '');
                        },
                      ),
                      if (i < filtered.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
              ),
          ],
        );

        if (!wide) {
          return Column(
            children: [
              Expanded(child: listPane),
              if (_selectedMechanic != null)
                Container(
                  constraints: const BoxConstraints(maxHeight: 360),
                  padding: const EdgeInsets.all(StitchSpacing.md),
                  child: SingleChildScrollView(
                    child: _buildMechanicDrawer(_selectedMechanic!),
                  ),
                ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: listPane),
            if (_selectedMechanic != null)
              Container(
                width: 360,
                decoration: const BoxDecoration(
                  color: StitchColors.card,
                  border: Border(
                    left: BorderSide(color: StitchColors.outlineVariant),
                  ),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(StitchSpacing.xl),
                  child: _buildMechanicDrawer(_selectedMechanic!),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildMechanicDrawer(Map<String, dynamic> m) {
    final status = m['status']?.toString() ?? 'pending';
    final uid = m['user_id']?.toString() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdminStatusBadge.forStatus(status),
        const SizedBox(height: StitchSpacing.sm),
        Text(
          m['shop_name'] ?? 'Unnamed shop',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: StitchSpacing.xs),
        Text(
          m['shop_address'] ?? 'No shop address provided',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: StitchSpacing.lg),
        Text(
          'Submitted documents',
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: StitchSpacing.xs),
        if (_loadingDocs)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: StitchSpacing.sm),
            child: LinearProgressIndicator(),
          )
        else if (_selectedDocs.isEmpty)
          Text(
            'No documents uploaded.',
            style: Theme.of(context).textTheme.bodySmall,
          )
        else
          Column(
            children: [
              for (final doc in _selectedDocs)
                Padding(
                  padding: const EdgeInsets.only(bottom: StitchSpacing.xs),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: StitchSpacing.sm,
                      vertical: StitchSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: StitchColors.surface,
                      borderRadius: BorderRadius.circular(StitchRadii.md),
                      border: Border.all(color: StitchColors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.description_outlined, size: 18),
                        const SizedBox(width: StitchSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _docLabel(doc['doc_type']?.toString() ?? ''),
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              Text(
                                doc['verified'] == true
                                    ? 'Verified'
                                    : 'Pending verification',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => _openDocument(doc),
                          child: const Text('View'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: StitchSpacing.lg),
        Text(
          'Reason (required if rejecting)',
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: StitchSpacing.xs),
        TextField(
          controller: _rejectReasonCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            hintText: 'e.g. Shop signboard photo is unclear',
          ),
        ),
        const SizedBox(height: StitchSpacing.lg),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: StitchColors.danger,
                  side: const BorderSide(color: StitchColors.danger),
                ),
                onPressed: () => mechanicStatus(
                  uid,
                  'rejected',
                  note: _rejectReasonCtrl.text,
                ),
                child: const Text('Reject'),
              ),
            ),
            const SizedBox(width: StitchSpacing.sm),
            Expanded(
              child: FilledButton(
                onPressed: () => mechanicStatus(uid, 'approved'),
                child: const Text('Approve'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRequestsView() {
    final filtered = _jobStatusFilter == 'all'
        ? jobs
        : jobs.where((j) => j['status']?.toString() == _jobStatusFilter).toList();

    return ListView(
      padding: const EdgeInsets.all(StitchSpacing.xl),
      children: [
        Wrap(
          spacing: StitchSpacing.sm,
          children: [
            for (final f in const ['all', 'requested', 'in_service', 'completed', 'cancelled'])
              ChoiceChip(
                label: Text(f.toUpperCase()),
                selected: _jobStatusFilter == f,
                onSelected: (_) => setState(() => _jobStatusFilter = f),
              ),
          ],
        ),
        const SizedBox(height: StitchSpacing.md),
        if (filtered.isEmpty)
          const AdminCard(child: Text('No requests match this filter.'))
        else
          AdminCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < filtered.length; i++) ...[
                  ListTile(
                    title: Text(
                      'Job #${filtered[i]['id'].toString().substring(0, 8)} · ${filtered[i]['vehicle_type'] ?? ''}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    subtitle: Text(
                      filtered[i]['pickup_address'] ?? 'Pickup location',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AdminStatusBadge.forStatus(
                          filtered[i]['status']?.toString() ?? '',
                        ),
                        const SizedBox(width: StitchSpacing.md),
                        Text(
                          VLinkFormatters.inr(
                            (filtered[i]['final_amount'] as num?) ??
                                (filtered[i]['agreed_price'] as num?) ??
                                0,
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                  if (i < filtered.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCustomersView() {
    final query = _customerSearchCtrl.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? customers
        : customers.where((c) {
            final name = (c['full_name'] ?? '').toString().toLowerCase();
            final phone = (c['phone'] ?? '').toString().toLowerCase();
            final email = (c['email'] ?? '').toString().toLowerCase();
            return name.contains(query) ||
                phone.contains(query) ||
                email.contains(query);
          }).toList();

    return ListView(
      padding: const EdgeInsets.all(StitchSpacing.xl),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: TextField(
            controller: _customerSearchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Search by name, phone, or email',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        const SizedBox(height: StitchSpacing.md),
        if (filtered.isEmpty)
          const AdminCard(child: Text('No customers found.'))
        else
          AdminCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < filtered.length; i++) ...[
                  ListTile(
                    title: Text(
                      filtered[i]['full_name'] ?? 'Unnamed customer',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    subtitle: Text(
                      filtered[i]['phone'] ?? filtered[i]['email'] ?? '',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AdminStatusBadge.forStatus(
                          filtered[i]['is_blocked'] == true
                              ? 'Blocked'
                              : 'Active',
                        ),
                        const SizedBox(width: StitchSpacing.md),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            foregroundColor: filtered[i]['is_blocked'] == true
                                ? StitchColors.onSurface
                                : StitchColors.danger,
                            side: BorderSide(
                              color: filtered[i]['is_blocked'] == true
                                  ? StitchColors.outline
                                  : StitchColors.danger,
                            ),
                          ),
                          onPressed: () => blockCustomer(
                            filtered[i]['id'],
                            filtered[i]['is_blocked'] != true,
                          ),
                          child: Text(
                            filtered[i]['is_blocked'] == true
                                ? 'Unblock'
                                : 'Block',
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < filtered.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildReviewsView() {
    return ListView(
      padding: const EdgeInsets.all(StitchSpacing.xl),
      children: [
        if (reviews.isEmpty)
          const AdminCard(child: Text('No reviews yet.'))
        else
          for (final r in reviews) ...[
            AdminCard(
              borderColor: r['hidden'] == true
                  ? StitchColors.danger
                  : StitchColors.outlineVariant,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AdminStatusBadge.forStatus(
                              r['hidden'] == true ? 'Hidden' : 'Published',
                            ),
                            const SizedBox(width: StitchSpacing.sm),
                            const Icon(
                              Icons.star,
                              size: 16,
                              color: StitchColors.warning,
                            ),
                            const SizedBox(width: StitchSpacing.xs),
                            Text(
                              '${r['rating'] ?? 0}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        if (r['comment'] != null) ...[
                          const SizedBox(height: StitchSpacing.sm),
                          Text(
                            r['comment'].toString(),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: StitchSpacing.md),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: () => toggleReviewHidden(
                      r['id'].toString(),
                      r['hidden'] != true,
                    ),
                    child: Text(
                      r['hidden'] == true ? 'Publish' : 'Hide review',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: StitchSpacing.sm),
          ],
      ],
    );
  }

  Future<void> _loadMechanicDocs(String uid) async {
    if (uid.isEmpty) {
      if (mounted) {
        setState(() {
          _selectedDocs = const [];
          _loadingDocs = false;
        });
      }
      return;
    }
    setState(() => _loadingDocs = true);
    try {
      final rows = await Supabase.instance.client
          .from('mechanic_documents')
          .select('id,doc_type,storage_path,verified,created_at')
          .eq('mechanic_id', uid)
          .order('created_at', ascending: false);
      if (!mounted || _selectedMechanic?['user_id']?.toString() != uid) return;
      setState(() {
        _selectedDocs = rows.map((e) => Map<String, dynamic>.from(e)).toList();
        _loadingDocs = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingDocs = false);
    }
  }

  String _docLabel(String docType) {
    switch (docType) {
      case 'id_proof':
        return 'ID Proof';
      case 'license':
        return 'License';
      case 'shop_proof':
        return 'Shop Proof';
      default:
        return 'Other Document';
    }
  }

  Future<void> _openDocument(Map<String, dynamic> doc) async {
    final path = doc['storage_path']?.toString() ?? '';
    if (path.isEmpty) return;
    try {
      final signedUrl = await Supabase.instance.client.storage
          .from('mechanic-documents')
          .createSignedUrl(path, 60);
      if (!mounted) return;
      final lower = path.toLowerCase();
      final isImage = lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.webp');
      if (isImage) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(_docLabel(doc['doc_type']?.toString() ?? '')),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(StitchRadii.md),
                      child: Image.network(
                        signedUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Padding(
                          padding: EdgeInsets.all(StitchSpacing.lg),
                          child: Text('Could not preview image.'),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  Text(
                    'Short-lived signed link (expires in 60s)',
                    style: Theme.of(ctx).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(signedUrl),
                  mode: LaunchMode.externalApplication,
                ),
                child: const Text('Open in browser'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      } else {
        await launchUrl(
          Uri.parse(signedUrl),
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to load document: $e')),
      );
    }
  }
}
