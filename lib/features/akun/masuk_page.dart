import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/input_angka.dart';
import '../../core/sesi.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';
import '../pengaturan/cadangan.dart';

/// Masuk atau daftar akun. Setelah berhasil, router otomatis membuka aplikasi.
class MasukPage extends ConsumerStatefulWidget {
  const MasukPage({super.key});

  @override
  ConsumerState<MasukPage> createState() => _MasukPageState();
}

class _MasukPageState extends ConsumerState<MasukPage> {
  final _kunci = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  final _usaha = TextEditingController();
  bool _daftar = false;
  bool _lihatSandi = false;
  bool _proses = false;

  @override
  void dispose() {
    _email.dispose();
    _sandi.dispose();
    _usaha.dispose();
    super.dispose();
  }

  Future<void> _kirim() async {
    if (!_kunci.currentState!.validate()) return;
    setState(() => _proses = true);
    final repo = ref.read(repoProvider);
    try {
      final hasil = _daftar
          ? await repo.daftar(_email.text.trim(), _sandi.text, _usaha.text.trim())
          : await repo.masuk(_email.text.trim(), _sandi.text);
      _sandi.clear();
      await ref.read(sesiProvider.notifier).masuk(hasil.token);
    } catch (e) {
      if (mounted) {
        tampilkanPesan(context, pesanGalat(e), galat: true);
        setState(() => _proses = false);
      }
    }
  }

  InputDecoration _gaya(String label, IconData ikon, {Widget? akhir}) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(ikon, size: 20),
        suffixIcon: akhir,
        filled: true,
        fillColor: AppColors.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.page,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _kunci,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(
                        child: IconTile(
                          ikon: LucideIcons.scale,
                          warna: TileWarna.lime,
                          ukuran: 64,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _daftar ? 'Buat akun Takar' : 'Masuk ke Takar',
                        textAlign: TextAlign.center,
                        style: gayaJudul(size: 26),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _daftar
                            ? 'Data resep & bahanmu tersimpan aman di akunmu.'
                            : 'Hitung HPP & harga jual resepmu.',
                        textAlign: TextAlign.center,
                        style: gayaTeks(size: 14, color: AppColors.muted),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        inputFormatters: [batasHuruf(254)],
                        decoration: _gaya('Email', LucideIcons.mail),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.isEmpty) return 'Email wajib diisi';
                          if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) {
                            return 'Alamat email tidak valid';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _sandi,
                        obscureText: !_lihatSandi,
                        autofillHints: [
                          _daftar ? AutofillHints.newPassword : AutofillHints.password,
                        ],
                        textInputAction:
                            _daftar ? TextInputAction.next : TextInputAction.done,
                        inputFormatters: [LengthLimitingTextInputFormatter(128)],
                        onFieldSubmitted: (_) => _daftar ? null : _kirim(),
                        decoration: _gaya(
                          'Kata sandi',
                          LucideIcons.lock,
                          akhir: IconButton(
                            tooltip: _lihatSandi ? 'Sembunyikan sandi' : 'Lihat sandi',
                            icon: Icon(
                              _lihatSandi ? LucideIcons.eyeOff : LucideIcons.eye,
                              size: 20,
                            ),
                            onPressed: () =>
                                setState(() => _lihatSandi = !_lihatSandi),
                          ),
                        ),
                        validator: (v) {
                          final t = v ?? '';
                          if (t.isEmpty) return 'Kata sandi wajib diisi';
                          if (_daftar && t.length < 8) {
                            return 'Minimal 8 karakter';
                          }
                          return null;
                        },
                      ),
                      if (_daftar) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _usaha,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.done,
                          inputFormatters: [batasHuruf(100)],
                          onFieldSubmitted: (_) => _kirim(),
                          decoration: _gaya(
                            'Nama usaha (boleh nanti)',
                            LucideIcons.store,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _proses ? null : _kirim,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          backgroundColor: AppColors.ink,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: _proses
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _daftar ? 'Daftar' : 'Masuk',
                                style: gayaTeks(
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _proses
                            ? null
                            : () => setState(() => _daftar = !_daftar),
                        child: Text(
                          _daftar
                              ? 'Sudah punya akun? Masuk'
                              : 'Belum punya akun? Daftar gratis',
                        ),
                      ),
                      const SizedBox(height: 24),
                      const BarisAlamatServer(),
                    ],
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
