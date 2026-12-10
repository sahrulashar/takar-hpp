import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/sesi.dart';
import '../features/admin/admin_page.dart';
import '../features/akun/masuk_page.dart';
import '../features/akun/pro_page.dart';
import '../features/analisis/balik_modal_page.dart';
import '../features/analisis/simulasi_page.dart';
import '../features/bahan/bahan_form_page.dart';
import '../features/bahan/bahan_page.dart';
import '../features/bahan/harga_pasar_page.dart';
import '../features/beranda/beranda_page.dart';
import '../features/onboarding/mulai_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/pengaturan/pengaturan_akun_page.dart';
import '../features/pengaturan/pengaturan_page.dart';
import '../features/resep/resep_detail_page.dart';
import '../features/resep/resep_editor_page.dart';
import '../features/resep/resep_page.dart';
import 'navigasi.dart';
import 'theme.dart';

final _kunciAkar = GlobalKey<NavigatorState>();

int _id(GoRouterState state) => int.parse(state.pathParameters['id']!);

int? _idQuery(GoRouterState state, String nama) =>
    int.tryParse(state.uri.queryParameters[nama] ?? '');

/// Alamat layar:
/// - `/masuk` masuk/daftar (semua layar lain butuh login), `/pro` paket Pro
/// - `/admin` halaman admin (hanya akun admin; server menolak akun lain)
/// - `/` cek server & onboarding, `/onboarding`
/// - `/beranda` (dashboard), `/pengaturan`
/// - `/resep`, `/resep/baru`, `/resep/:id`, `/resep/:id/ubah`
/// - `/bahan`, `/bahan/baru`, `/bahan/harga-pasar`, `/bahan/:id`
/// - `/balik-modal?resep=ID`, `/simulasi?bahan=ID`
final routerProvider = Provider<GoRouter>((ref) {
  // Router dibuat sekali; perubahan login hanya memicu redirect ulang.
  final sudahMasuk = ValueNotifier<bool>(ref.read(sesiProvider) != null);
  ref.listen(sesiProvider, (_, token) => sudahMasuk.value = token != null);
  ref.onDispose(sudahMasuk.dispose);
  return GoRouter(
    navigatorKey: _kunciAkar,
    initialLocation: '/',
    refreshListenable: sudahMasuk,
    redirect: (_, state) {
      final diMasuk = state.matchedLocation == '/masuk';
      if (!sudahMasuk.value) return diMasuk ? null : '/masuk';
      return diMasuk ? '/' : null;
    },
    routes: _rute,
  );
});

final _rute = <RouteBase>[
  GoRoute(path: '/masuk', builder: (_, _) => const MasukPage()),
  GoRoute(path: '/pro', builder: (_, _) => const ProPage()),
  GoRoute(path: '/admin', builder: (_, _) => const AdminPage()),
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
            routes: [
              GoRoute(
                path: 'akun',
                parentNavigatorKey: _kunciAkar,
                builder: (_, _) => const PengaturanAkunPage(),
              ),
            ],
          ),
        ],
      ),
    ],
  ),
];

/// Kerangka dengan navigasi bawah melayang (design/layar/02-beranda.html):
/// Beranda, Resep, tombol tambah, Bahan, Lainnya (pengaturan).
///
/// Pindah menu memakai animasi ringan: halaman tujuan memudar masuk sambil naik
/// sedikit (220 ms). Tidak ada animasi jika HP diatur "kurangi animasi".
class BerandaShell extends StatefulWidget {
  const BerandaShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  State<BerandaShell> createState() => _BerandaShellState();
}

class _BerandaShellState extends State<BerandaShell>
    with SingleTickerProviderStateMixin {
  late final _masuk = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final _pudar = CurvedAnimation(
    parent: _masuk,
    curve: AppMotion.baseCurve,
  );
  late final _geser = Tween(
    begin: const Offset(0, 0.015),
    end: Offset.zero,
  ).animate(_pudar);

  @override
  void didUpdateWidget(BerandaShell lama) {
    super.didUpdateWidget(lama);
    if (lama.shell.currentIndex != widget.shell.currentIndex &&
        !MediaQuery.disableAnimationsOf(context)) {
      _masuk.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pudar.dispose();
    _masuk.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    return Scaffold(
      extendBody: true,
      backgroundColor: AppColors.page,
      body: FadeTransition(
        opacity: _pudar,
        child: SlideTransition(position: _geser, child: shell),
      ),
      bottomNavigationBar: NavMelayang(
        indeks: shell.currentIndex,
        onPilih: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}
