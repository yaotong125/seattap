import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/brand_mark.dart';

/// Shown only while the session is resolving; the router moves on automatically.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 72),
            const SizedBox(height: Gap.lg),
            Text('SeatTap', style: Theme.of(context).textTheme.headlineSmall),
          ],
        ),
      ),
    );
  }
}
