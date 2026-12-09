import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/bahan/bahan_form_page.dart';
import '../features/bahan/bahan_page.dart';
import '../features/bahan/harga_pasar_page.dart';
import '../features/beranda/beranda_page.dart';
import '../features/onboarding/mulai_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/pengaturan/pengaturan_page.dart';
import '../features/resep/resep_detail_page.dart';
import '../features/resep/resep_editor_page.dart';
import '../features/resep/resep_page.dart';

final _kunciAkar = GlobalKey<NavigatorState>();

int _id(GoRouterState state) => int.parse(state.pathParameters['id']!);

/// Alamat layar:
/// - `/` cek server & onboarding, `/onboarding`
/// - `/beranda` (dashboard), `/pengaturan`
/// - `/resep`, `/resep/baru`, `/resep/:id`, `/resep/:id/ubah`
/// - `/bahan`, `/bahan/baru`, `/bahan/harga-pasar`, `/bahan/:id`
final router = GoRouter(
  navigatorKey: _kunciAkar,
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (_, _) => const MulaiPage()),
    GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingPage()),
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => BerandaShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/beranda', builder: (_, _) => const BerandaPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/resep',
              builder: (_, _) => const ResepPage(),
              routes: [
                GoRoute(
                  path: 'baru',
                  parentNavigatorKey: _kunciAkar,
                  builder: (_, _) => const ResepEditorPage(),
                ),
                GoRoute(
                  path: ':id',
                  parentNavigatorKey: _kunciAkar,
                  builder: (_, s) => ResepDetailPage(id: _id(s)),
                  routes: [
                    GoRoute(
                      path: 'ubah',
                      parentNavigatorKey: _kunciAkar,
                      builder: (_, s) => ResepEditorPage(id: _id(s)),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/bahan',
              builder: (_, _) => const BahanPage(),
              routes: [
                GoRoute(
                  path: 'baru',
                  parentNavigatorKey: _kunciAkar,
                  builder: (_, _) => const BahanFormPage(),
                ),
                GoRoute(
                  path: 'harga-pasar',
                  parentNavigatorKey: _kunciAkar,
                  builder: (_, _) => const HargaPasarPage(),
                ),
                GoRoute(
                  path: ':id',
                  parentNavigatorKey: _kunciAkar,
                  builder: (_, s) => BahanFormPage(id: _id(s)),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/pengaturan',
              builder: (_, _) => const PengaturanPage(),
            ),
          ],
        ),
      ],
    ),
  ],
);

/// Kerangka dengan navigasi bawah: Beranda, Resep, Bahan, Pengaturan.
class BerandaShell extends StatelessWidget {
  const BerandaShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Resep',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Bahan',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Pengaturan',
          ),
        ],
      ),
    );
  }
}
