import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/location/location_service.dart';
import 'package:vlink_mobile/core/media/image_upload_service.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/mechanic_onboarding/data/mechanic_repository.dart';
import 'package:vlink_mobile/features/mechanic_onboarding/presentation/shop_location_picker_card.dart';

/// Partner onboarding screen matching `ShopSetup.html` & `Verification.html`.
class BecomeMechanicScreen extends ConsumerStatefulWidget {
  const BecomeMechanicScreen({super.key});

  @override
  ConsumerState<BecomeMechanicScreen> createState() =>
      _BecomeMechanicScreenState();
}

class _BecomeMechanicScreenState extends ConsumerState<BecomeMechanicScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _shopCtrl;
  late final TextEditingController _expCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _shopAddressCtrl;
  GeoPoint _shopPin = LocationService.defaultFallbackChennai;
  bool _shopPinConfirmed = false;
  final Set<VehicleType> _vehicleTypes = {VehicleType.bike};
  double _radiusKm = 10;

  CompressedPhoto? _idDoc;
  CompressedPhoto? _licenseDoc;
  CompressedPhoto? _shopPhoto;
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(sessionControllerProvider).profile;
    _shopCtrl = TextEditingController();
    _expCtrl = TextEditingController(text: '3');
    _phoneCtrl = TextEditingController(text: profile?.phone ?? '');
    _shopAddressCtrl = TextEditingController();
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
    _shopCtrl.dispose();
    _expCtrl.dispose();
    _phoneCtrl.dispose();
    _shopAddressCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile(
    ValueChanged<CompressedPhoto> assign, {
    int maxBytes = ImageUploadService.maxPhotoBytes,
  }) async {
    final res = await ref
        .read(imageUploadServiceProvider)
        .pickAndCompress(source: ImageSource.gallery, maxBytes: maxBytes);
    if (!mounted) return;
    res.when(
      ok: (photo) {
        if (photo != null) setState(() => assign(photo));
      },
      err: (e) {
        final message = e.code == 'photo_too_large'
            ? 'That file is too large. Choose a smaller image (maximum 1 MB).'
            : 'The document could not be selected. Try a JPG or PNG image.';
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      },
    );
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    if (!_shopPinConfirmed) {
      setState(() {
        _errorText =
            'Please place and confirm your shop pin on the map before submitting.';
      });
      return;
    }
    final repo = ref.read(mechanicRepositoryProvider);
    final client = ref.read(supabaseClientProvider);
    final userId = client?.auth.currentUser?.id;
    if (repo == null || client == null || userId == null) return;

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    final exp = int.tryParse(_expCtrl.text.trim()) ?? 1;
    final appRes = await repo.becomeMechanic(
      shopName: _shopCtrl.text,
      experienceYears: exp.clamp(0, 60),
      vehicleTypes: _vehicleTypes.toList(growable: false),
      phone: _phoneCtrl.text,
    );

    final appErr = appRes.when(ok: (_) => null, err: (e) => e);
    if (appErr != null) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = localizeAppError(appErr, VLinkLocalizations.of(context));
      });
      return;
    }

    await repo.updateMechanicProfile(
      mechanicId: userId,
      serviceRadiusKm: _radiusKm,
    );
    final locRes = await repo.updateShopLocation(
      lat: _shopPin.lat,
      lng: _shopPin.lng,
      address: _shopAddressCtrl.text,
    );
    final locErr = locRes.when(ok: (_) => null, err: (e) => e);
    if (locErr != null) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText =
            'Could not save your shop location: ${localizeAppError(locErr, VLinkLocalizations.of(context))} Please try again.';
      });
      return;
    }

    final uploader = ref.read(imageUploadServiceProvider);
    String? uploadError;
    if (_idDoc != null) {
      final up = await uploader.uploadBytes(
        client: client,
        bucket: 'mechanic-documents',
        userId: userId,
        bytes: _idDoc!.bytes,
      );
      await up.when(
        ok: (p) => repo.saveDocumentRow(
          mechanicId: userId,
          docType: 'id_proof',
          storagePath: p,
        ),
        err: (_) async {
          uploadError = 'ID proof upload failed. Try a JPG or PNG under 1 MB.';
        },
      );
    }
    if (_licenseDoc != null) {
      final up = await uploader.uploadBytes(
        client: client,
        bucket: 'mechanic-documents',
        userId: userId,
        bytes: _licenseDoc!.bytes,
      );
      await up.when(
        ok: (p) => repo.saveDocumentRow(
          mechanicId: userId,
          docType: 'license',
          storagePath: p,
        ),
        err: (_) async {
          uploadError = 'Licence upload failed. Try a JPG or PNG under 1 MB.';
        },
      );
    }
    if (_shopPhoto != null) {
      final up = await uploader.uploadBytes(
        client: client,
        bucket: 'mechanic-photos',
        userId: userId,
        bytes: _shopPhoto!.bytes,
      );
      await up.when(
        ok: (p) =>
            repo.savePhotoRow(mechanicId: userId, kind: 'shop', storagePath: p),
        err: (_) async {
          uploadError =
              'Shop photo upload failed. Try a JPG or PNG under 500 KB.';
        },
      );
    }

    if (!mounted) return;
    if (uploadError != null) {
      setState(() {
        _submitting = false;
        _errorText = uploadError;
      });
      return;
    }
    await ref.read(sessionControllerProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Shop setup',
        subtitle: 'Set up your shop and upload documents',
        trailing: StitchIconButton(
          icon: Icons.logout,
          tooltip: l10n.signOut,
          size: StitchSizes.headerIconButton,
          onPressed: () =>
              ref.read(sessionControllerProvider.notifier).signOut(),
        ),
      ),
      bottomBar: Container(
        decoration: const BoxDecoration(
          color: StitchColors.surface,
          border: Border(top: BorderSide(color: StitchColors.outlineVariant)),
        ),
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchButton(
          label: _submitting ? 'Submitting...' : l10n.submitApplication,
          icon: Icons.send_outlined,
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: _submitting ? null : _submit,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StitchCard(
                backgroundColor: StitchColors.primaryContainer,
                borderColor: StitchColors.outline,
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      color: StitchColors.onPrimaryContainer,
                    ),
                    const SizedBox(width: StitchSpacing.md),
                    Expanded(
                      child: Text(
                        l10n.becomeMechanicWarning,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: StitchColors.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: StitchSpacing.lg),
              StitchCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StitchTextField(
                      label: l10n.shopNameLabel,
                      controller: _shopCtrl,
                      validator: (v) => VLinkValidators.isValidName(v)
                          ? null
                          : l10n.shopNameLabel,
                    ),
                    const SizedBox(height: StitchSpacing.md),
                    StitchTextField(
                      label: l10n.experienceYearsLabel,
                      controller: _expCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final n = int.tryParse(v?.trim() ?? '');
                        return (n == null || n < 0 || n > 60)
                            ? l10n.experienceYearsLabel
                            : null;
                      },
                    ),
                    const SizedBox(height: StitchSpacing.md),
                    StitchTextField(
                      label: l10n.phoneLabel,
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      prefixIcon: Icons.call_outlined,
                      validator: (v) => VLinkValidators.isValidIndianPhone(v)
                          ? null
                          : l10n.phoneInvalid,
                    ),
                    const SizedBox(height: StitchSpacing.md),
                    Text(
                      'Vehicles you repair',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: StitchSpacing.xs),
                    Wrap(
                      spacing: StitchSpacing.sm,
                      children: VehicleType.values.map((t) {
                        final selected = _vehicleTypes.contains(t);
                        return FilterChip(
                          selected: selected,
                          selectedColor: StitchColors.primaryContainer,
                          label: Text(
                            t == VehicleType.bike
                                ? l10n.vehicleBike
                                : l10n.vehicleCar,
                          ),
                          onSelected: (on) {
                            setState(() {
                              if (on) {
                                _vehicleTypes.add(t);
                              } else if (_vehicleTypes.length > 1) {
                                _vehicleTypes.remove(t);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: StitchSpacing.md),
                    Text(
                      l10n.serviceRadiusLabel(_radiusKm.round()),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    Slider(
                      min: 2,
                      max: 30,
                      divisions: 28,
                      value: _radiusKm,
                      activeColor: StitchColors.onSurface,
                      onChanged: (v) => setState(() => _radiusKm = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: StitchSpacing.lg),
              ShopLocationPickerCard(
                initialPoint: _shopPin,
                addressController: _shopAddressCtrl,
                onLocationChanged: (p) => _shopPin = p,
                onConfirmedChanged: (c) => setState(() {
                  _shopPinConfirmed = c;
                  if (c && _errorText != null) _errorText = null;
                }),
              ),
              if (!_shopPinConfirmed) ...[
                const SizedBox(height: StitchSpacing.xs),
                Text(
                  'Confirm your shop pin on the map to enable submission.',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: StitchColors.warning,
                  ),
                ),
              ],
              const SizedBox(height: StitchSpacing.lg),
              Text(
                l10n.uploadDocumentsTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: StitchSpacing.sm),
              StitchCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _DocUploadRow(
                      icon: Icons.badge_outlined,
                      title: 'Identity document',
                      subtitle: _idDoc?.previewName ?? 'JPG or PNG · max 1 MB',
                      uploaded: _idDoc != null,
                      onTap: () => _pickFile(
                        (p) => _idDoc = p,
                        maxBytes: ImageUploadService.maxDocBytes,
                      ),
                    ),
                    const Divider(height: 1),
                    _DocUploadRow(
                      icon: Icons.description_outlined,
                      title: 'Licence document',
                      subtitle:
                          _licenseDoc?.previewName ?? 'JPG or PNG · max 1 MB',
                      uploaded: _licenseDoc != null,
                      onTap: () => _pickFile(
                        (p) => _licenseDoc = p,
                        maxBytes: ImageUploadService.maxDocBytes,
                      ),
                    ),
                    const Divider(height: 1),
                    _DocUploadRow(
                      icon: Icons.storefront_outlined,
                      title: 'Shop photo',
                      subtitle:
                          _shopPhoto?.previewName ?? 'JPG or PNG · max 500 KB',
                      uploaded: _shopPhoto != null,
                      onTap: () => _pickFile((p) => _shopPhoto = p),
                    ),
                  ],
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: StitchSpacing.lg),
                StitchCard(
                  backgroundColor: StitchColors.dangerContainer,
                  borderColor: StitchColors.danger,
                  child: Text(
                    _errorText!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: StitchColors.onDangerContainer,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: StitchSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocUploadRow extends StatelessWidget {
  const _DocUploadRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.uploaded,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool uploaded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
        icon,
        color: uploaded ? StitchColors.success : StitchColors.onSurface,
      ),
      title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
      subtitle: Text(subtitle, style: Theme.of(context).textTheme.labelSmall),
      trailing: StitchStatusBadge(
        label: uploaded ? 'Ready' : 'Upload',
        backgroundColor: uploaded
            ? StitchColors.successContainer
            : StitchColors.surfaceSubtle,
        foregroundColor: uploaded
            ? StitchColors.onSuccessContainer
            : StitchColors.onSurface,
      ),
      onTap: onTap,
    );
  }
}
