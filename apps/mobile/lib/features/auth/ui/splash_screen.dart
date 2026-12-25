import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colorScheme.surface,
      body: const SafeArea(
        child: Center(
          child: NotBrandMark(size: 216, semanticLabel: AppStrings.appName),
        ),
      ),
    );
  }
}
