import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/form_widgets.dart';
import '../viewmodel/edit_profile_viewmodel.dart';

class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key});

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: ref.read(editProfileViewModelProvider).user.displayName);
  late final _phone = TextEditingController(text: ref.read(editProfileViewModelProvider).user.phone);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final ok = await ref.read(editProfileViewModelProvider.notifier).pickPhoto();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn\'t open photo gallery.')),
      );
    }
  }

  Future<void> _save() async {
    final vm = ref.read(editProfileViewModelProvider.notifier);
    if (!_formKey.currentState!.validate()) return;
    if (!vm.isDirty(displayName: _name.text, phone: _phone.text)) {
      context.pop();
      return;
    }
    FocusScope.of(context).unfocus();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await vm.save(displayName: _name.text, phone: _phone.text);
    if (!mounted) return;
    if (ok) {
      messenger.showSnackBar(const SnackBar(content: Text('Profile updated')));
      context.pop();
    } else {
      messenger.showSnackBar(
          const SnackBar(content: Text('Couldn\'t save changes. Please try again.')));
    }
  }

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your edits to this profile will be lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final state = ref.watch(editProfileViewModelProvider);
    final vm = ref.read(editProfileViewModelProvider.notifier);
    final dirty = vm.isDirty(displayName: _name.text, phone: _phone.text);
    final user = state.user;

    return PopScope(
      canPop: !dirty || state.isSaving || state.discardConfirmed,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          // Rebuild with canPop = true first, then leave.
          vm.confirmDiscard();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.pop();
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: SafeArea(
          child: Form(
            key: _formKey,
            onChanged: () => setState(() {}),
            child: ListView(
              padding: const EdgeInsets.all(Gap.xl),
              children: [
                Center(
                  child: Column(
                    children: [
                      Semantics(
                        button: true,
                        label: 'Change profile photo',
                        child: GestureDetector(
                          onTap: state.isSaving ? null : _pickPhoto,
                          child: Stack(
                            children: [
                              state.newPhoto != null
                                  ? CircleAvatar(
                                      radius: 44, backgroundImage: MemoryImage(state.newPhoto!))
                                  : UserAvatar(
                                      name: user.displayName, photoUrl: user.photoUrl, size: 88),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: AppColors.ink,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: AppColors.white, width: 2),
                                  ),
                                  child: const Icon(Icons.photo_camera_outlined,
                                      size: 16, color: AppColors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: state.isSaving ? null : _pickPhoto,
                        child: const Text('Change photo'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.lg),
                LabeledField(
                  label: 'Full name',
                  controller: _name,
                  enabled: !state.isSaving,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  validator: (v) => Validators.required(v, 'Name'),
                ),
                const SizedBox(height: Gap.lg),
                LabeledField(
                  label: 'Phone number',
                  controller: _phone,
                  hint: 'e.g. +60 12-345 6789',
                  enabled: !state.isSaving,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  validator: Validators.phone,
                ),
                const SizedBox(height: Gap.xxl),
                Text('Managed by your exam officer', style: t.labelMedium),
                const SizedBox(height: Gap.sm),
                InfoRow(icon: Icons.mail_outline, label: 'Email', value: user.email),
                InfoRow(icon: Icons.verified_user_outlined, label: 'Role', value: user.role.label),
                InfoRow(
                    icon: Icons.badge_outlined,
                    label: 'Staff ID',
                    value: user.staffId.isEmpty ? '—' : user.staffId),
                const SizedBox(height: Gap.xxl),
                PrimaryButton(
                  label: 'Save changes',
                  loading: state.isSaving,
                  onPressed: dirty ? _save : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
