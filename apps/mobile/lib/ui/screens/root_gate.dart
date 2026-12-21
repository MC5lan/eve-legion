import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/session_controller.dart';
import 'home_shell.dart';
import 'onboarding_screen.dart';
import 'welcome_screen.dart';

class RootGate extends ConsumerWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final child = !session.signedIn
        ? const WelcomeScreen()
        : !session.hasWorkspace
        ? const OnboardingScreen()
        : const HomeShell();
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (session.busy)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: LinearProgressIndicator(minHeight: 2),
            ),
          ),
      ],
    );
  }
}
