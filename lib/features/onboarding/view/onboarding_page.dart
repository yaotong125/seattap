import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../viewmodel/onboarding_viewmodel.dart';

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _controller = PageController();

  void _finish() {
    ref.read(onboardingViewModelProvider.notifier).completeOnboarding();
    context.go(Routes.signIn);
  }

  void _next(bool isLast) {
    if (isLast) {
      _finish();
      return;
    }
    final duration = AppMotion.of(context, AppMotion.normal);
    if (duration == Duration.zero) {
      _controller.jumpToPage((_controller.page?.round() ?? 0) + 1);
    } else {
      _controller.nextPage(duration: duration, curve: Curves.easeOut);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final state = ref.watch(onboardingViewModelProvider);
    const slides = OnboardingViewModel.slides;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: Gap.sm),
                  child: AnimatedOpacity(
                    opacity: state.isLast ? 0 : 1,
                    duration: AppMotion.of(context, AppMotion.fast),
                    child:
                        TextButton(onPressed: state.isLast ? null : _finish, child: const Text('Skip')),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: slides.length,
                onPageChanged: ref.read(onboardingViewModelProvider.notifier).setPage,
                itemBuilder: (_, i) {
                  final s = slides[i];
                  return Center(
                    child: SingleChildScrollView(
                      padding: Gap.page,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(Radii.dialog),
                              border: Border.all(color: AppColors.divider),
                            ),
                            child: Icon(s.icon, size: 32, color: AppColors.ink),
                          ),
                          const SizedBox(height: Gap.xl),
                          Text(s.title, style: t.headlineSmall, textAlign: TextAlign.center),
                          const SizedBox(height: Gap.md),
                          Text(
                            s.body,
                            style: t.bodyLarge?.copyWith(color: AppColors.gray),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
              child: Column(
                children: [
                  Semantics(
                    label: 'Page ${state.pageIndex + 1} of ${state.totalPages}',
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < slides.length; i++)
                          AnimatedContainer(
                            duration: AppMotion.of(context, const Duration(milliseconds: 200)),
                            margin: const EdgeInsets.symmetric(horizontal: Gap.xs),
                            width: i == state.pageIndex ? 24 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == state.pageIndex ? AppColors.ink : AppColors.border,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Gap.xl),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => _next(state.isLast),
                      child: Text(state.isLast ? 'Get Started' : 'Next'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
