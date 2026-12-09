import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Layar pembuka: memuat pengaturan, lalu ke onboarding (sekali saja) atau ke beranda.
class MulaiPage extends ConsumerWidget {
  const MulaiPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pengaturan = ref.watch(pengaturanProvider);
    final data = pengaturan.value;
    if (data != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.go(data.onboardingSelesai ? '/beranda' : '/onboarding');
        }
      });
    }
    return Scaffold(
      body: SafeArea(
        child: pengaturan.hasError
            ? TampilanGalat(
                galat: pengaturan.error!,
                onCoba: () => ref.invalidate(pengaturanProvider),
              )
            : _Logo(),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.scale, size: 72, color: tema.colorScheme.primary),
          const SizedBox(height: 12),
          Text(
            'Takar',
            style: tema.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: tema.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 24),
          const SizedBox.square(
            dimension: 28,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ],
      ),
    );
  }
}
