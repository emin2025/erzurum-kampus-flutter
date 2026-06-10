import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/app_text_field.dart';
import 'package:flutter/material.dart';

import 'NoteRequestService.dart';

class NoteRequestScreen extends StatefulWidget {
  const NoteRequestScreen({super.key});

  @override
  State<NoteRequestScreen> createState() => _NoteRequestScreenState();
}

class _NoteRequestScreenState extends State<NoteRequestScreen> {
  final _formKey = GlobalKey<FormState>();

  final _dersAdiCtrl  = TextEditingController();
  final _fakulteCtrl  = TextEditingController();
  final _bolumCtrl    = TextEditingController();
  final _aciklamaCtrl = TextEditingController();

  String _seciliDonem    = '1. Dönem';
  String _seciliSinavTipi = 'Vize';
  bool   _gonderiyor     = false;

  static const _donemler = [
    '1. Dönem', '2. Dönem', '3. Dönem', '4. Dönem',
    '5. Dönem', '6. Dönem', '7. Dönem', '8. Dönem',
    'Hazırlık', 'Yüksek Lisans', 'Doktora',
  ];

  static const _sinavTipleri = ['Vize', 'Final', 'Büt', 'Quiz', 'Genel'];

  static const _sinavRenkleri = {
    'Vize':  Color(0xFF6366F1),
    'Final': Color(0xFFEF4444),
    'Büt':   Color(0xFFF59E0B),
    'Quiz':  Color(0xFF10B981),
    'Genel': Color(0xFF64748B),
  };

  @override
  void dispose() {
    _dersAdiCtrl.dispose();
    _fakulteCtrl.dispose();
    _bolumCtrl.dispose();
    _aciklamaCtrl.dispose();
    super.dispose();
  }

  Future<void> _gonder() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _gonderiyor = true);
    try {
      await NoteRequestService.instance.talepOlustur({
        'dersAdi':   _dersAdiCtrl.text.trim(),
        'fakulte':   _fakulteCtrl.text.trim(),
        'bolum':     _bolumCtrl.text.trim(),
        'donem':     _seciliDonem,
        'sinavTipi': _seciliSinavTipi,
        'aciklama':  _aciklamaCtrl.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Talebiniz paylaşıldı! 🎉'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.all(16),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Hata: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _gonderiyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          'Not İste',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bilgi Banner
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 18, color: AppColors.accent),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Aradığın ders notunu burada iste. Elinde olan öğrenciler sana yükleyebilir.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.accent,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Ders Adı
              _buildSection(
                baslik: 'Ders Adı *',
                icon: Icons.menu_book_rounded,
                child: AppTextField(
                  controller: _dersAdiCtrl,
                  label: 'Örn: Veri Yapıları ve Algoritmalar',
                  prefixIcon: Icons.menu_book_rounded,
                  textInputAction: TextInputAction.next,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Ders adı zorunludur'
                      : null,
                ),
              ),

              // Sınav Tipi
              _buildSection(
                baslik: 'Sınav Tipi',
                icon: Icons.quiz_rounded,
                child: _SinavTipiSecici(
                  tipler: _sinavTipleri,
                  renkler: _sinavRenkleri,
                  secili: _seciliSinavTipi,
                  onChange: (v) => setState(() => _seciliSinavTipi = v),
                ),
              ),

              // Fakülte + Bölüm
              _buildSection(
                baslik: 'Bölüm Bilgileri',
                icon: Icons.school_rounded,
                child: Column(
                  children: [
                    AppTextField(
                      controller: _bolumCtrl,
                      label: 'Bölüm *',
                      prefixIcon: Icons.school_rounded,
                      textInputAction: TextInputAction.next,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Bölüm zorunludur'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      controller: _fakulteCtrl,
                      label: 'Fakülte (İsteğe Bağlı)',
                      prefixIcon: Icons.account_balance_rounded,
                      textInputAction: TextInputAction.next,
                    ),
                  ],
                ),
              ),

              // Dönem
              _buildSection(
                baslik: 'Dönem',
                icon: Icons.calendar_month_rounded,
                child: _DonemSecici(
                  donemler: _donemler,
                  secili: _seciliDonem,
                  onChange: (v) => setState(() => _seciliDonem = v),
                ),
              ),

              // Açıklama
              _buildSection(
                baslik: 'Açıklama (İsteğe Bağlı)',
                icon: Icons.notes_rounded,
                child: TextField(
                  controller: _aciklamaCtrl,
                  maxLines: 4,
                  minLines: 3,
                  maxLength: 500,
                  style: const TextStyle(
                      fontSize: 14, color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText:
                        'Hangi konuları kapsayor olmasını istiyorsun? (örn: 4-6. haftalar, linked list)',
                    hintStyle: const TextStyle(
                        fontSize: 13, color: AppColors.textMuted),
                    filled: true,
                    fillColor: AppColors.surfaceSecondary,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                          color: AppColors.accent, width: 1.5),
                    ),
                    counterStyle: const TextStyle(
                        fontSize: 11, color: AppColors.textMuted),
                  ),
                ),
              ),

              const SizedBox(height: 8),

              // Gönder Butonu
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: _gonderiyor ? null : _gonder,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        AppColors.accent.withValues(alpha: 0.5),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  icon: _gonderiyor
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded, size: 20),
                  label: Text(
                    _gonderiyor ? 'Gönderiliyor...' : 'Talebi Paylaş',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSection({
    required String baslik,
    required IconData icon,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Icon(icon, size: 15, color: AppColors.accent),
              const SizedBox(width: 6),
              Text(
                baslik,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
        child,
        const SizedBox(height: 20),
      ],
    );
  }
}

// ── Sınav Tipi Seçici ─────────────────────────────────────────────────────────

class _SinavTipiSecici extends StatelessWidget {
  final List<String> tipler;
  final Map<String, Color> renkler;
  final String secili;
  final ValueChanged<String> onChange;

  const _SinavTipiSecici({
    required this.tipler,
    required this.renkler,
    required this.secili,
    required this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: tipler.map((tip) {
        final renk = renkler[tip] ?? AppColors.textSecondary;
        final isSelected = secili == tip;
        return GestureDetector(
          onTap: () => onChange(tip),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: isSelected ? renk : AppColors.surfaceSecondary,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? renk : AppColors.border,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Text(
              tip,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ── Dönem Seçici ──────────────────────────────────────────────────────────────

class _DonemSecici extends StatelessWidget {
  final List<String> donemler;
  final String secili;
  final ValueChanged<String> onChange;
  const _DonemSecici(
      {required this.donemler,
      required this.secili,
      required this.onChange});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: secili,
          isExpanded: true,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          borderRadius: BorderRadius.circular(12),
          style: const TextStyle(
              fontSize: 14, color: AppColors.textPrimary),
          icon: const Icon(Icons.keyboard_arrow_down_rounded,
              color: AppColors.textSecondary),
          items: donemler
              .map((d) => DropdownMenuItem(value: d, child: Text(d)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChange(v);
          },
        ),
      ),
    );
  }
}
