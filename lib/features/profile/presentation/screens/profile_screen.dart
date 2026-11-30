import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/app_providers.dart';
import '../../../../app/router.dart';
import '../../../../core/formatting/date_formatter.dart';
import '../../../../core/formatting/phone_formatter.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/app_haptics.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../../auth/domain/entities/auth_user.dart';
import '../../../security/presentation/widgets/pin_setup_sheet.dart';
import '../../../security/presentation/widgets/pin_verify_sheet.dart';

/// Halaman Profil Pengguna — MyFinance Minimal & Clean UI.
///
/// Desain Ringan & Elegan:
/// - Hero Profile Avatar dengan inisial dan badge status cloud.
/// - Tile aksi sederhana satu baris (single-line) tanpa deskripsi panjang terpotong.
/// - Informasi Akun terstruktur rapi.
/// - Penyimpanan Cloud yang informatif dengan pembersih cache perangkat.
/// - Keamanan Akun terintegrasi (PIN & Biometrik).
/// - Bantuan & Informasi ramah pengguna (FAQ, Dukungan CS, Privasi, Tentang).
/// - Tombol Keluar dari Akun.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  String _getInitials(String name, String email) {
    final source = name.trim().isNotEmpty ? name.trim() : email.trim();
    if (source.isEmpty) return 'U';
    final parts = source.split(RegExp(r'[\s.@]+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    return source.substring(0, source.length >= 2 ? 2 : 1).toUpperCase();
  }

  String _formatStorageSize(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  void _copyToClipboard(BuildContext context, String text, String label) {
    unawaited(AppHaptics.selection());
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label berhasil disalin ke clipboard'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _clearImageCache(BuildContext context) {
    unawaited(AppHaptics.medium());
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Cache pratinjau gambar berhasil dibersihkan.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showSignOutDialog(BuildContext context, WidgetRef ref, String email) {
    unawaited(AppHaptics.selection());
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Akun Cloud'),
        content: Text(
          'Apakah Anda yakin ingin keluar dari akun $email?\n\n'
          'Sesi pada perangkat ini akan diakhiri. Seluruh data transaksi, dompet, dan struk Anda tetap tersimpan aman di Cloud.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(authControllerProvider.notifier).signOut();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Berhasil keluar dari akun cloud.')),
                );
              }
            },
            child: const Text('Keluar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _sendPasswordResetEmail(BuildContext context, WidgetRef ref, String email) async {
    unawaited(AppHaptics.selection());
    final confirm = await MinimalDialog.showConfirm(
      context,
      title: 'Kirim Tautan Atur Ulang Sandi?',
      message: 'Tautan reset kata sandi akan dikirim ke alamat email:\n$email',
      confirmText: 'Kirim Email',
    );

    if (confirm == true && context.mounted) {
      await ref.read(authControllerProvider.notifier).sendPasswordReset(email: email);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tautan pengaturan ulang sandi telah dikirim ke email Anda.')),
        );
      }
    }
  }

  void _showHelpCenterModal(BuildContext context) {
    unawaited(AppHaptics.light());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    const faqs = [
      _FaqItem(
        question: 'Bagaimana cara memindai struk otomatis (OCR)?',
        answer: 'Buka menu Transaksi atau tombol (+) di navigasi bawah, pilih "Pindai Struk (OCR)", lalu ambil foto atau unggah gambar struk belanja Anda. Sistem akan mengekstrak tanggal, pedagang, dan nominal transaksi secara instan.',
      ),
      _FaqItem(
        question: 'Bagaimana cara menambah rekening bank atau e-wallet?',
        answer: 'Buka menu "Dompet", ketuk tombol (+) di pojok kanan atas, pilih tipe dompet (Rekening Bank, E-Wallet, atau Tunai), lalu pilih template kartu bank favorit Anda (BCA, Mandiri, BRI, BNI, Jago, GoPay, OVO, dll).',
      ),
      _FaqItem(
        question: 'Apakah data keuangan saya aman di Cloud?',
        answer: 'Sangat aman. Setiap akun memiliki partisi privat terenkripsi. Hanya Anda yang memiliki akses ke data transaksi dan gambar struk Anda. Anda juga dapat mengaktifkan proteksi PIN 6-digit dan Biometrik/Face ID.',
      ),
      _FaqItem(
        question: 'Apakah pencatatan saldo bebas pembulatan?',
        answer: 'Ya. MyFinance menggunakan arsitektur buku besar integer Rupiah tanpa desimal mengambang (*Zero Rounding Error*), sehingga saldo kas dan ringkasan mutasi selalu tepat hingga digit rupiah terakhir.',
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.surfaceModalDark : AppColors.surfaceModalLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusXl)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: ListView(
                controller: scrollController,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Pusat Bantuan & Tanya Jawab',
                    style: AppTypography.title2.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Temukan jawaban atas pertanyaan umum seputar MyFinance.',
                    style: AppTypography.caption.copyWith(
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ...faqs.map((faq) => Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? AppColors.borderDark : AppColors.borderLight,
                        width: 0.8,
                      ),
                    ),
                    child: ExpansionTile(
                      shape: const Border(),
                      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      leading: Icon(
                        Icons.help_outline_rounded,
                        size: 20,
                        color: isDark ? AppColors.incomeDark : AppColors.incomeLight,
                      ),
                      title: Text(
                        faq.question,
                        style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                      ),
                      children: [
                        Text(
                          faq.answer,
                          style: AppTypography.body.copyWith(
                            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  )),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showContactSupportModal(BuildContext context) {
    unawaited(AppHaptics.light());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark ? AppColors.surfaceModalDark : AppColors.surfaceModalLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusXl)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Hubungi Dukungan Pengguna',
                  style: AppTypography.title2.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Punya pertanyaan, kritik, atau butuh bantuan penggunaan aplikasi?',
                  style: AppTypography.caption.copyWith(
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark ? AppColors.borderDark : AppColors.borderLight,
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                        ),
                        child: const Icon(Icons.headset_mic_rounded, color: Color(0xFF3B82F6), size: 22),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Email Dukungan',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.grey),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'support@myfinance.app',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () {
                          _copyToClipboard(context, 'support@myfinance.app', 'Email Dukungan');
                          Navigator.pop(ctx);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.mail_outline_rounded, size: 18),
                    label: const Text('Salin Alamat Email'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      _copyToClipboard(context, 'support@myfinance.app', 'Email Dukungan');
                      Navigator.pop(ctx);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showPrivacyPolicyModal(BuildContext context) {
    unawaited(AppHaptics.light());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.surfaceModalDark : AppColors.surfaceModalLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusXl)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.88,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: ListView(
                controller: scrollController,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Kebijakan Privasi Pengguna',
                    style: AppTypography.title2.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Komitmen kami dalam menjaga kerahasiaan data finansial Anda.',
                    style: AppTypography.caption.copyWith(
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    '1. Privasi Mutlak\n'
                    'Data transaksi, rekening, dan catatan keuangan Anda terisolasi aman secara privat. Data tidak pernah dibagikan, dipindahtangankan, atau dijual ke pihak ketiga.\n\n'
                    '2. Penyimpanan Terenkripsi\n'
                    'Semua berkas struk hasil pindaian dan riwayat transaksi disimpan di cloud privat terenkripsi dengan protokol keamanan terstandarisasi industri.\n\n'
                    '3. Hak Akses Penuh Milik Anda\n'
                    'Anda memiliki hak penuh untuk menambah, menyunting, mengekspor, atau menghapus seluruh catatan keuangan akun Anda kapan pun diperlukan.\n\n'
                    '4. Proteksi Perangkat Lokal\n'
                    'Untuk keamanan ekstra di ponsel Anda, kami menyediakan penguncian PIN 6-digit dan autentikasi biometrik lokal yang berjalan aman di perangkat.',
                    style: TextStyle(fontSize: 13, height: 1.6),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAboutAppModal(BuildContext context) {
    unawaited(AppHaptics.light());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark ? AppColors.surfaceModalDark : AppColors.surfaceModalLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusXl)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 30),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'MyFinance',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                ),
                const SizedBox(height: 2),
                Text(
                  'Versi 1.0.0 (Build 2026.11)',
                  style: TextStyle(fontSize: 12, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                ),
                const SizedBox(height: 14),
                Text(
                  'Aplikasi pembukuan finansial pribadi yang tenang, presisi, dan terintegrasi dengan penyimpanan cloud privat.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, height: 1.45, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Tutup', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showEditProfileModal(BuildContext context, WidgetRef ref, AuthUser? user) {
    unawaited(AppHaptics.selection());
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rawPhone = user?.phone?.trim() ?? '';
    final initialPhone = rawPhone.startsWith('0') ? '+62${rawPhone.substring(1)}' : rawPhone;
    final nameController = TextEditingController(text: user?.name ?? '');
    final phoneController = TextEditingController(text: initialPhone);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: isDark ? AppColors.surfaceModalDark : AppColors.surfaceModalLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusXl)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Kelola Informasi Kontak',
                  style: AppTypography.title2.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Perbarui nama lengkap dan nomor telepon akun Anda.',
                  style: AppTypography.caption.copyWith(
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 20),
                AppTextField(
                  label: 'Nama Lengkap',
                  hintText: 'Nama lengkap Anda',
                  controller: nameController,
                  keyboardType: TextInputType.name,
                  prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Nomor Telepon',
                  hintText: 'Contoh: +628123456789',
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                    const IndonesianPhoneInputFormatter(),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      unawaited(AppHaptics.medium());
                      final success = await ref.read(authControllerProvider.notifier).updateProfile(
                        name: nameController.text.trim(),
                        phone: phoneController.text.trim(),
                      );
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(success ? 'Profil berhasil diperbarui.' : 'Gagal memperbarui profil.'),
                            ),
                          );
                        }
                      }
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Simpan Perubahan', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authUser = ref.watch(authCurrentUserProvider);
    final storageBytesAsync = ref.watch(totalReceiptStorageBytesProvider);
    final lockState = ref.watch(appLockControllerProvider);

    final bgScaffold = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;
    final cardColor = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final dividerColor = isDark ? AppColors.dividerDark : AppColors.dividerLight;
    final textSecondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final email = authUser?.email ?? 'Pengguna MyFinance';
    final name = authUser?.name;
    final phone = authUser?.phone;
    final initials = _getInitials(name ?? '', email);
    final createdAtStr = authUser?.createdAt != null
        ? DateFormatter.formatDate(authUser!.createdAt!)
        : 'Baru saja';

    return Scaffold(
      backgroundColor: bgScaffold,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Profil Pengguna'),
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
          ),
          onPressed: () {
            unawaited(AppHaptics.light());
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go(AppRouter.home);
            }
          },
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
          backgroundColor: cardColor,
          onRefresh: () async {
            ref.invalidate(totalReceiptStorageBytesProvider);
            ref.invalidate(authCurrentUserProvider);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            children: [
              // Hero Profile Header
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                        border: Border.all(
                          color: isDark ? AppColors.incomeDark.withValues(alpha: 0.4) : AppColors.incomeLight.withValues(alpha: 0.3),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          initials,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: isDark ? AppColors.incomeDark : AppColors.incomeLight,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (name != null && name.trim().isNotEmpty) ...[
                      Text(
                        name.trim(),
                        style: AppTypography.title2.copyWith(fontWeight: FontWeight.w700),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        email,
                        style: AppTypography.body.copyWith(color: textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    ] else ...[
                      Text(
                        email,
                        style: AppTypography.title2.copyWith(fontWeight: FontWeight.w700),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (isDark ? AppColors.incomeDark : AppColors.incomeLight).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                        border: Border.all(
                          color: (isDark ? AppColors.incomeDark : AppColors.incomeLight).withValues(alpha: 0.3),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark ? AppColors.incomeDark : AppColors.incomeLight,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            authUser?.isEmailConfirmed == true
                                ? 'Akun Cloud Terverifikasi'
                                : 'Sesi Cloud Aktif',
                            style: AppTypography.caption.copyWith(
                              color: isDark ? AppColors.incomeDark : AppColors.incomeLight,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Group 1: INFORMASI AKUN
              _buildSectionHeader('INFORMASI AKUN', isDark),
              _buildGroupCard(
                isDark: isDark,
                borderColor: borderColor,
                cardColor: cardColor,
                children: [
                  _buildInfoTile(
                    icon: Icons.person_outline_rounded,
                    iconColor: const Color(0xFF3B82F6),
                    title: 'Nama Lengkap',
                    value: (name != null && name.trim().isNotEmpty) ? name.trim() : 'Belum diisi',
                    isDark: isDark,
                    showChevron: true,
                    onTap: () => _showEditProfileModal(context, ref, authUser),
                  ),
                  Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                  _buildInfoTile(
                    icon: Icons.mail_outline_rounded,
                    iconColor: const Color(0xFF3B82F6),
                    title: 'Alamat Email',
                    value: email,
                    isDark: isDark,
                    onTap: () => _copyToClipboard(context, email, 'Email'),
                    trailing: Icon(Icons.copy_rounded, size: 16, color: textSecondary.withValues(alpha: 0.8)),
                  ),
                  Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                  _buildInfoTile(
                    icon: Icons.phone_outlined,
                    iconColor: const Color(0xFF3B82F6),
                    title: 'Nomor Telepon',
                    value: (phone != null && phone.trim().isNotEmpty) ? phone.trim() : 'Belum diatur',
                    isDark: isDark,
                    trailingBadge: (phone != null && phone.trim().isNotEmpty) ? 'Terdaftar' : null,
                    showChevron: true,
                    onTap: () => _showEditProfileModal(context, ref, authUser),
                  ),
                  Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                  _buildInfoTile(
                    icon: Icons.calendar_today_outlined,
                    iconColor: const Color(0xFF3B82F6),
                    title: 'Member Sejak',
                    value: createdAtStr,
                    isDark: isDark,
                  ),
                ],
              ),

              const SizedBox(height: 22),

              // Group 2: PENYIMPANAN CLOUD
              _buildSectionHeader('PENYIMPANAN CLOUD', isDark),
              _buildGroupCard(
                isDark: isDark,
                borderColor: borderColor,
                cardColor: cardColor,
                children: [
                  _buildInfoTile(
                    icon: Icons.cloud_outlined,
                    iconColor: const Color(0xFF0EA5E9),
                    title: 'Kapasitas Gambar Struk',
                    value: storageBytesAsync.when(
                      data: (bytes) => _formatStorageSize(bytes),
                      loading: () => 'Memuat...',
                      error: (_, __) => '-',
                    ),
                    isDark: isDark,
                    trailingBadge: 'Cloud Storage',
                  ),
                  Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                  _buildActionTile(
                    icon: Icons.cleaning_services_outlined,
                    iconColor: const Color(0xFFF59E0B),
                    title: 'Bersihkan Cache Gambar',
                    isDark: isDark,
                    onTap: () => _clearImageCache(context),
                  ),
                ],
              ),

              const SizedBox(height: 22),

              // Group 3: KEAMANAN & KREDENSIAL
              _buildSectionHeader('KEAMANAN & KREDENSIAL', isDark),
              _buildGroupCard(
                isDark: isDark,
                borderColor: borderColor,
                cardColor: cardColor,
                children: [
                  // Switch Kunci Aplikasi
                  SwitchListTile.adaptive(
                    value: lockState.isAppLockEnabled,
                    activeColor: isDark ? const Color(0xFF22C55E) : AppColors.incomeLight,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                    secondary: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: (lockState.isAppLockEnabled
                                ? (isDark ? const Color(0xFF22C55E) : AppColors.incomeLight)
                                : (isDark ? Colors.white70 : Colors.black54))
                            .withValues(alpha: isDark ? 0.16 : 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.lock_outline_rounded,
                        color: lockState.isAppLockEnabled
                            ? (isDark ? const Color(0xFF22C55E) : AppColors.incomeLight)
                            : (isDark ? Colors.white70 : Colors.black54),
                        size: 18,
                      ),
                    ),
                    title: Text(
                      'Kunci Aplikasi',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white : AppColors.textPrimaryLight,
                        letterSpacing: -0.2,
                      ),
                    ),
                    subtitle: Text(
                      lockState.isAppLockEnabled
                          ? (lockState.isBiometricsAvailable && lockState.isBiometricsEnabled
                              ? 'Aktif • ${lockState.biometricLabel} & PIN'
                              : 'Aktif • PIN 6-digit')
                          : 'Nonaktif',
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                    onChanged: (enabled) async {
                      unawaited(AppHaptics.light());
                      if (!context.mounted) return;
                      if (enabled) {
                        final result = await PinSetupSheet.show(context);
                        if (result == true && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Kunci aplikasi berhasil diaktifkan.')),
                          );
                        }
                      } else {
                        final verified = await PinVerifySheet.show(
                          context,
                          title: 'Matikan Kunci Aplikasi',
                          subtitle: 'Masukkan kode sandi PIN untuk menonaktifkan keamanan',
                          onPinEntered: (pin) =>
                              ref.read(appLockControllerProvider.notifier).disableAppLock(pin),
                        );
                        if (verified == true && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Kunci aplikasi telah dinonaktifkan.')),
                          );
                        }
                      }
                    },
                  ),

                  if (lockState.isAppLockEnabled) ...[
                    Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                    _buildActionTile(
                      icon: Icons.pin_outlined,
                      iconColor: const Color(0xFF10B981),
                      title: 'Ubah Kode Sandi PIN',
                      isDark: isDark,
                      onTap: () async {
                        unawaited(AppHaptics.light());
                        if (!context.mounted) return;
                        final verified = await PinVerifySheet.show(
                          context,
                          title: 'Verifikasi PIN Saat Ini',
                          subtitle: 'Masukkan kode sandi lama Anda terlebih dahulu',
                          onPinEntered: (pin) =>
                              ref.read(appLockControllerProvider.notifier).unlockWithPin(pin),
                        );

                        if (verified == true && context.mounted) {
                          final changed = await PinSetupSheet.show(context, isChangingPin: true);
                          if (changed == true && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Kode sandi PIN berhasil diubah.')),
                            );
                          }
                        }
                      },
                    ),

                    if (lockState.isBiometricsAvailable) ...[
                      Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                      SwitchListTile.adaptive(
                        value: lockState.isBiometricsEnabled,
                        activeColor: isDark ? const Color(0xFF22C55E) : AppColors.incomeLight,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                        secondary: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.16 : 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.fingerprint_rounded, color: Color(0xFF10B981), size: 18),
                        ),
                        title: Text(
                          'Buka dengan ${lockState.biometricLabel}',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white : AppColors.textPrimaryLight,
                            letterSpacing: -0.2,
                          ),
                        ),
                        onChanged: (val) {
                          unawaited(AppHaptics.light());
                          ref.read(appLockControllerProvider.notifier).setBiometricsEnabled(val);
                        },
                      ),
                    ],
                  ],

                  Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                  _buildActionTile(
                    icon: Icons.lock_reset_rounded,
                    iconColor: const Color(0xFF3B82F6),
                    title: 'Ubah Kata Sandi',
                    isDark: isDark,
                    onTap: () => _sendPasswordResetEmail(context, ref, email),
                  ),
                ],
              ),

              const SizedBox(height: 22),

              // Group 4: BANTUAN & INFORMASI
              _buildSectionHeader('BANTUAN & INFORMASI', isDark),
              _buildGroupCard(
                isDark: isDark,
                borderColor: borderColor,
                cardColor: cardColor,
                children: [
                  _buildActionTile(
                    icon: Icons.help_outline_rounded,
                    iconColor: const Color(0xFF8B5CF6),
                    title: 'Pusat Bantuan & FAQ',
                    isDark: isDark,
                    onTap: () => _showHelpCenterModal(context),
                  ),
                  Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                  _buildActionTile(
                    icon: Icons.support_agent_rounded,
                    iconColor: const Color(0xFF0EA5E9),
                    title: 'Hubungi Dukungan',
                    isDark: isDark,
                    onTap: () => _showContactSupportModal(context),
                  ),
                  Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                  _buildActionTile(
                    icon: Icons.privacy_tip_outlined,
                    iconColor: const Color(0xFF14B8A6),
                    title: 'Kebijakan Privasi',
                    isDark: isDark,
                    onTap: () => _showPrivacyPolicyModal(context),
                  ),
                  Divider(height: 1, thickness: 0.6, indent: 56, color: dividerColor),
                  _buildActionTile(
                    icon: Icons.info_outline_rounded,
                    iconColor: const Color(0xFF3B82F6),
                    title: 'Tentang Aplikasi',
                    isDark: isDark,
                    trailingText: 'v1.0.0',
                    onTap: () => _showAboutAppModal(context),
                  ),
                ],
              ),

              const SizedBox(height: 28),

              // Group 5: TOMBOL KELUAR
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: Icon(
                    Icons.logout_rounded,
                    size: 19,
                    color: isDark ? AppColors.expenseDark : AppColors.expenseLight,
                  ),
                  label: Text(
                    'Keluar dari Akun',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.expenseDark : AppColors.expenseLight,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: (isDark ? AppColors.expenseDark : AppColors.expenseLight).withValues(alpha: 0.35),
                      width: 0.8,
                    ),
                    backgroundColor: (isDark ? AppColors.expenseDark : AppColors.expenseLight).withValues(alpha: 0.06),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _showSignOutDialog(context, ref, email),
                ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGroupCard({
    required bool isDark,
    required Color borderColor,
    required Color cardColor,
    required List<Widget> children,
  }) {
    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 0.8),
        ),
        child: Column(
          children: children,
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          letterSpacing: 0.8,
          fontWeight: FontWeight.w600,
          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          fontSize: 11.5,
        ),
      ),
    );
  }

  /// Tile Aksi Ringan & Bersih (Single-Line Action Tile)
  Widget _buildActionTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required bool isDark,
    VoidCallback? onTap,
    String? trailingText,
    bool showChevron = true,
  }) {
    final textPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final iconBg = iconColor.withValues(alpha: isDark ? 0.15 : 0.10);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12.5),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            if (trailingText != null) ...[
              Text(
                trailingText,
                style: TextStyle(
                  fontSize: 13,
                  color: textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 6),
            ],
            if (showChevron)
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: textSecondary.withValues(alpha: 0.6),
              ),
          ],
        ),
      ),
    );
  }

  /// Tile Informasi Data (Key-Value Info Tile)
  Widget _buildInfoTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String value,
    required bool isDark,
    VoidCallback? onTap,
    Widget? trailing,
    String? trailingBadge,
    bool showChevron = false,
  }) {
    final textPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final iconBg = iconColor.withValues(alpha: isDark ? 0.15 : 0.10);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11.5),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (trailingBadge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isDark ? AppColors.incomeDark : AppColors.incomeLight).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  trailingBadge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.incomeDark : AppColors.incomeLight,
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            if (trailing != null) ...[
              trailing,
              const SizedBox(width: 4),
            ],
            if (showChevron)
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: textSecondary.withValues(alpha: 0.6),
              ),
          ],
        ),
      ),
    );
  }
}

class _FaqItem {
  final String question;
  final String answer;

  const _FaqItem({
    required this.question,
    required this.answer,
  });
}
