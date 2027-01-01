import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../viewmodel/profile_viewmodel.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(profileUserProvider);
    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const SafeArea(child: ReadableContent(child: ProfileSkeleton())),
      );
    }
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        leading: BackButton(
          onPressed: () => context.canPop() ? context.pop() : context.go(homeFor(user.role)),
        ),
        actions: [
          IconButton(
            tooltip: 'Edit Profile',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push(Routes.editProfile),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: SafeArea(
        child: ReadableContent(
          child: ListView(
            padding: const EdgeInsets.all(Gap.xl),
            children: [
              Center(child: UserAvatar(name: user.displayName, photoUrl: user.photoUrl, size: 88)),
              const SizedBox(height: Gap.lg),
              Text(user.displayName, style: t.headlineSmall, textAlign: TextAlign.center),
              const SizedBox(height: Gap.sm),
              Center(child: StatusBadge(label: user.role.label, tone: BadgeTone.info)),
              const SizedBox(height: Gap.xxl),
              const Divider(),
              InfoRow(icon: Icons.mail_outline, label: 'Email', value: user.email),
              InfoRow(
                  icon: Icons.badge_outlined,
                  label: 'Staff ID',
                  value: user.staffId.isEmpty ? 'Not set' : user.staffId),
              InfoRow(
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  value: user.phone.isEmpty ? 'Not set' : user.phone),
              const Divider(),
            ],
          ),
        ),
      ),
    );
  }
}
