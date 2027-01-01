import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/brand_mark.dart';
import '../../../core/widgets/common_widgets.dart';
import '../viewmodel/onboarding_viewmodel.dart';

class WelcomePage extends ConsumerWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xl),
                  child: ReadableContent(
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () {
                            ref.read(onboardingViewModelProvider.notifier).completeOnboarding();
                            context.go(Routes.signIn);
                          },
                          child: const Text('Skip'),
                        ),
                      ),
                      const Spacer(),
                      const BrandMark(size: 64),
                      const SizedBox(height: Gap.xl),
                      Text('Welcome to SeatTap',
                          style: t.headlineMedium, textAlign: TextAlign.center),
                      const SizedBox(height: Gap.md),
                      Text(
                        'Your exam invigilation companion — schedules, venues, and seat '
                        'check-ins in one place.',
                        style: t.bodyLarge?.copyWith(color: AppColors.gray),
                        textAlign: TextAlign.center,
                      ),
                      const Spacer(flex: 2),
                      const SizedBox(height: Gap.lg),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => context.go(Routes.onboarding),
                          child: const Text('Next'),
                        ),
                      ),
                    ],
                  ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
