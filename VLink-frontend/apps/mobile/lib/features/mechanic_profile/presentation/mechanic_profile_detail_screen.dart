import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/location/location_service.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/mechanic_onboarding/data/mechanic_repository.dart';
import 'package:vlink_mobile/features/mechanic_onboarding/presentation/shop_location_picker_card.dart';

class MechanicProfileDetailScreen extends ConsumerStatefulWidget {
  const MechanicProfileDetailScreen({super.key, required this.documents});

  final bool documents;

  @override
  ConsumerState<MechanicProfileDetailScreen> createState() =>
      _MechanicProfileDetailScreenState();
}

class _MechanicProfileDetailScreenState
    extends ConsumerState<MechanicProfileDetailScreen> {
  late final TextEditingController _addressCtrl;
  GeoPoint _shopPin = LocationService.defaultFallbackChennai;
  bool _shopPinConfirmed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final mechanic = ref.read(sessionControllerProvider).mechanic;
    _addressCtrl = TextEditingController(text: mechanic?.shopAddress ?? '');
    Future.microtask(() async {
      final res = await ref.read(locationServiceProvider).getCurrentOrFallback();
      if (!mounted) return;
      if (res.hasPermission) {
        setState(() => _shopPin = res.point);
      }
    });
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveShopLocation() async {
    if (_saving || !_shopPinConfirmed) return;
    final repo = ref.read(mechanicRepositoryProvider);
    if (repo == null) return;
    setState(() => _saving = true);
    final res = await repo.updateShopLocation(
      lat: _shopPin.lat,
      lng: _shopPin.lng,
      address: _addressCtrl.text,
    );
    if (!mounted) return;
    await res.when(
      ok: (_) async {
        await ref.read(sessionControllerProvider.notifier).refresh();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Shop location saved.')),
        );
      },
      err: (e) async {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(localizeAppError(e, VLinkLocalizations.of(context))),
          ),
        );
      },
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final mechanic = session.mechanic;

    return StitchScaffold(
      header: StitchStickyHeader(
        title: widget.documents
            ? 'Documents & verification'
            : 'Shop profile setup',
        onBack: () => context.pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        children: widget.documents
            ? [
                StitchCard(
                  backgroundColor: mechanic?.status == MechanicStatus.approved
                      ? StitchColors.successContainer
                      : StitchColors.warningContainer,
                  borderColor: mechanic?.status == MechanicStatus.approved
                      ? StitchColors.success
                      : StitchColors.warning,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Documents submitted',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: StitchSpacing.xs),
                      Text(
                        mechanic?.status == MechanicStatus.approved
                            ? 'Your mechanic documents have been approved.'
                            : 'Your documents are being reviewed by the VLink admin team.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: StitchSpacing.lg),
                StitchCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Accepted uploads',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: StitchSpacing.sm),
                      const Text('• Identity proof'),
                      const SizedBox(height: StitchSpacing.xs),
                      const Text('• Licence or shop proof'),
                      const SizedBox(height: StitchSpacing.xs),
                      const Text('• Shop photo'),
                    ],
                  ),
                ),
              ]
            : [
                StitchCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mechanic?.shopName ?? 'Your shop',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: StitchSpacing.sm),
                      Text('${mechanic?.experienceYears ?? 0} years experience'),
                      const SizedBox(height: StitchSpacing.xs),
                      Text(
                        'Service radius: ${mechanic?.serviceRadiusKm.toStringAsFixed(0) ?? '—'} km',
                      ),
                      if (mechanic?.shopAddress?.isNotEmpty == true) ...[
                        const SizedBox(height: StitchSpacing.xs),
                        Text('Shop address: ${mechanic!.shopAddress!}'),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: StitchSpacing.lg),
                ShopLocationPickerCard(
                  initialPoint: _shopPin,
                  addressController: _addressCtrl,
                  onLocationChanged: (p) => _shopPin = p,
                  onConfirmedChanged: (c) =>
                      setState(() => _shopPinConfirmed = c),
                ),
                const SizedBox(height: StitchSpacing.md),
                StitchButton(
                  label: _saving ? 'Saving...' : 'Save shop location',
                  icon: Icons.save_outlined,
                  minHeight: StitchSizes.primaryButtonHeight,
                  onPressed: (_saving || !_shopPinConfirmed)
                      ? null
                      : _saveShopLocation,
                ),
              ],
      ),
    );
  }
}
