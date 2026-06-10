import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'Note.dart';
import 'NoteService.dart';

class NoteEditScreen extends StatefulWidget {
  final Note note;
  const NoteEditScreen({super.key, required this.note});

  @override
  State<NoteEditScreen> createState() => _NoteEditScreenState();
}

class _NoteEditScreenState extends State<NoteEditScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _baslikCtrl;
  late final TextEditingController _dersCtrl;
  late final TextEditingController _bolumCtrl;
  late final TextEditingController _universiteCtrl;
  late final TextEditingController _aciklamaCtrl;
  late final TextEditingController _fiyatCtrl;
  late final TextEditingController _etiketCtrl;

  late String _seciliDonem;
  late List<String> _etiketler;

  bool _kaydediliyor = false;

  static const _donemler = [
    '1. Dönem', '2. Dönem', '3. Dönem', '4. Dönem',
    '5. Dönem', '6. Dönem', '7. Dönem', '8. Dönem',
    'Hazırlık', 'Yüksek Lisans', 'Doktora',
  ];

  @override
  void initState() {
    super.initState();
    final n = widget.note;
    _baslikCtrl = TextEditingController(text: n.baslik);
    _dersCtrl = TextEditingController(text: n.ders);
    _bolumCtrl = TextEditingController(text: n.bolum);
    _universiteCtrl = TextEditingController(text: n.universite);
    _aciklamaCtrl = TextEditingController(text: n.aciklama);
    _fiyatCtrl = TextEditingController(
        text: n.fiyat != null ? n.fiyat!.toStringAsFixed(0) : '');
    _etiketCtrl = TextEditingController();
    _seciliDonem = _donemler.contains(n.donem) ? n.donem : _donemler.first;
    _etiketler = List.from(n.etiketler);
  }

  @override
  void dispose() {
    _baslikCtrl.dispose();
    _dersCtrl.dispose();
    _bolumCtrl.dispose();
    _universiteCtrl.dispose();
    _aciklamaCtrl.dispose();
    _fiyatCtrl.dispose();
    _etiketCtrl.dispose();
    super.dispose();
  }

  void _etiketEkle() {
    final etiket = _etiketCtrl.text.trim().replaceAll('#', '');
    if (etiket.isEmpty || _etiketler.contains(etiket)) return;
    if (_etiketler.length >= 8) {
      _snackbar('En fazla 8 etiket ekleyebilirsiniz.', isHata: true);
      return;
    }
    setState(() {
      _etiketler.add(etiket);
      _etiketCtrl.clear();
    });
  }

  Future<void> _kaydet() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _kaydediliyor = true);
    try {
      final guncellemeler = <String, dynamic>{
        'baslik': _baslikCtrl.text.trim(),
        'ders': _dersCtrl.text.trim(),
        'bolum': _bolumCtrl.text.trim(),
        'universite': _universiteCtrl.text.trim(),
        'donem': _seciliDonem,
        'aciklama': _aciklamaCtrl.text.trim(),
        'etiketler': _etiketler,
        if (widget.note.paylasimTuru == 'satis' &&
            _fiyatCtrl.text.isNotEmpty)
          'fiyat':
              double.tryParse(_fiyatCtrl.text.replaceAll(',', '.')) ?? 0.0,
      };
      await NoteService.instance.notGuncelle(widget.note.id, guncellemeler);
      if (!mounted) return;
      _snackbar('Notunuz güncellendi.');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      _snackbar('Güncelleme başarısız: $e', isHata: true);
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  void _snackbar(String mesaj, {bool isHata = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(mesaj),
      backgroundColor: isHata ? AppColors.error : AppColors.success,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isSatis = widget.note.paylasimTuru == 'satis';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          'Notu Düzenle',
          style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _kaydediliyor
                ? const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: AppColors.accent, strokeWidth: 2),
                    ),
                  )
                : TextButton(
                    onPressed: _kaydet,
                    child: const Text(
                      'Kaydet',
                      style: TextStyle(
                          color: AppColors.accent,
                          fontWeight: FontWeight.w700,
                          fontSize: 15),
                    ),
                  ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSection(
                baslik: 'Başlık *',
                icon: Icons.title_rounded,
                child: _FormField(
                  controller: _baslikCtrl,
                  hint: 'Not başlığı',
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Başlık zorunlu' : null,
                ),
              ),
              const SizedBox(height: 16),

              _buildSection(
                baslik: 'Ders *',
                icon: Icons.menu_book_rounded,
                child: _FormField(
                  controller: _dersCtrl,
                  hint: 'Ders adı',
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Ders adı zorunlu' : null,
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: _buildSection(
                      baslik: 'Bölüm',
                      icon: Icons.school_rounded,
                      child:
                          _FormField(controller: _bolumCtrl, hint: 'Bölüm'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildSection(
                      baslik: 'Üniversite',
                      icon: Icons.account_balance_rounded,
                      child: _FormField(
                          controller: _universiteCtrl, hint: 'Üniversite'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              _buildSection(
                baslik: 'Dönem',
                icon: Icons.calendar_month_rounded,
                child: _DonemSecici(
                  donemler: _donemler,
                  secili: _seciliDonem,
                  onChanged: (v) => setState(() => _seciliDonem = v),
                ),
              ),
              const SizedBox(height: 16),

              if (isSatis) ...[
                _buildSection(
                  baslik: 'Fiyat (₺)',
                  icon: Icons.sell_rounded,
                  child: _FormField(
                    controller: _fiyatCtrl,
                    hint: 'Örn: 25',
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              _buildSection(
                baslik: 'Açıklama',
                icon: Icons.notes_rounded,
                child: _FormField(
                  controller: _aciklamaCtrl,
                  hint: 'Notunuz hakkında kısa bir açıklama...',
                  maxLines: 4,
                ),
              ),
              const SizedBox(height: 16),

              _buildSection(
                baslik: 'Etiketler',
                icon: Icons.label_rounded,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _FormField(
                            controller: _etiketCtrl,
                            hint: 'Etiket ekle (Enter)',
                            onFieldSubmitted: (_) => _etiketEkle(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: _etiketEkle,
                          icon: const Icon(Icons.add_rounded),
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    if (_etiketler.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _etiketler
                            .map((e) => _EtiketChip(
                                  etiket: e,
                                  onSil: () => setState(
                                      () => _etiketler.remove(e)),
                                ))
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: _kaydediliyor ? null : _kaydet,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  icon: _kaydediliyor
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.save_rounded, size: 20),
                  label: Text(
                    _kaydediliyor ? 'Kaydediliyor...' : 'Değişiklikleri Kaydet',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700),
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
        Row(children: [
          Icon(icon, size: 16, color: AppColors.accent),
          const SizedBox(width: 6),
          Text(baslik,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary)),
        ]),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _DonemSecici extends StatelessWidget {
  final List<String> donemler;
  final String secili;
  final ValueChanged<String> onChanged;
  const _DonemSecici(
      {required this.donemler,
      required this.secili,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: secili,
          isExpanded: true,
          items: donemler
              .map((d) => DropdownMenuItem(value: d, child: Text(d)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
          style: const TextStyle(
              fontSize: 14,
              color: AppColors.textPrimary,
              fontFamily: 'Poppins'),
          dropdownColor: AppColors.surface,
          icon: const Icon(Icons.keyboard_arrow_down_rounded,
              color: AppColors.textMuted),
        ),
      ),
    );
  }
}

class _EtiketChip extends StatelessWidget {
  final String etiket;
  final VoidCallback onSil;
  const _EtiketChip({required this.etiket, required this.onSil});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('#$etiket',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accent)),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onSil,
            child: const Icon(Icons.close_rounded,
                size: 14, color: AppColors.accent),
          ),
        ],
      ),
    );
  }
}

class _FormField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onFieldSubmitted;

  const _FormField({
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.onFieldSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      onFieldSubmitted: onFieldSubmitted,
      style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle:
            const TextStyle(color: AppColors.textMuted, fontSize: 13),
        filled: true,
        fillColor: AppColors.surfaceSecondary,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error),
        ),
      ),
    );
  }
}
