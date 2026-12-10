import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/analisis/balik_modal_page.dart';
import '../features/analisis/simulasi_page.dart';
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
import 'navigasi.dart';

final _kunciAkar = GlobalKey<NavigatorState>();

int _id(GoRouterState state) => int.parse(state.pathParameters['id']!);

int? _idQuery(GoRouterState state, String nama) =>
    int.tryParse(state.uri.queryParameters[nama] ?? '');

/// Alamat layar:
/// - `/` cek server & onboarding, `/onboarding`
/// - `/beranda` (dashboard), `/pengaturan`
/// - `/resep`, `/resep/baru`, `/resep/:id`, `/resep/:id/ubah`
/// - `/bahan`, `/bahan/baru`, `/bahan/harga-pasar`, `/bahan/:id`
/// - `/balik-modal?resep=ID`, `/simulasi?bahan=ID`
final router = GoRouter(
  navigatorKey: _kunciAkar,
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (_, _) => const MulaiPage()),
    GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingPage()),
    GoRoute(
      path: '/balik-modal',
      builder: (_, s) => BalikModalPage(resepId: _idQuery(s, 'resep')),
    ),
    GoRoute(
      path: '/simulasi',
      builder: (_, s) => SimulasiPage(bahanId: _idQuery(s, 'bahan')),
    ),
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

/// Kerangka dengan navigasi bawah melayang (design/layar/02-beranda.html):
/// Beranda, Resep, tombol tambah, Bahan, Lainnya (pengaturan).
class BerandaShell extends StatelessWidget {
  const BerandaShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: NavMelayang(
        indeks: shell.currentIndex,
        onPilih: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}
