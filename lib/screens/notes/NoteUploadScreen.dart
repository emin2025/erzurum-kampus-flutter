import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/app_text_field.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'NoteRequestService.dart';
import 'NoteService.dart';

class NoteUploadScreen extends StatefulWidget {
  /// Bir not talebini karşılamak için doldurulur.
  final String? talepId;
  final String? talepRequesterId;
  final String? talepDersAdi;

  const NoteUploadScreen({
    super.key,
    this.talepId,
    this.talepRequesterId,
    this.talepDersAdi,
  });

  @override
  State<NoteUploadScreen> createState() => _NoteUploadScreenState();
}

class _NoteUploadScreenState extends State<NoteUploadScreen> {
  final _formKey = GlobalKey<FormState>();

  // ── Controllerlar ──────────────────────────────
  final _baslikCtrl = TextEditingController();
  final _dersCtrl = TextEditingController();
  final _bolumCtrl = TextEditingController();
  final _universitiCtrl = TextEditingController();
  final _aciklamaCtrl = TextEditingController();
  final _fiyatCtrl = TextEditingController();
  final _etiketCtrl = TextEditingController();

  // ── State ─────────────────────────────────────
  String _notTuru = 'pdf'; // 'pdf' | 'metin'

  // PDF modu
  File? _pdfDosyasi;
  String? _pdfAdi;
  File? _kapakResmi;
  final List<File> _previewResimler = [];

  // Metin modu
  final _icerikCtrl = TextEditingController();
  final List<File> _metinResimleri = [];

  String _seciliDonem = '1. Dönem';
  String _paylasimTuru = 'bagis'; // 'bagis' | 'satis'
  List<String> _etiketler = [];

  bool _yukleniyor = false;
  double _ilerleme = 0;

  static const _donemler = [
    '1. Dönem',
    '2. Dönem',
    '3. Dönem',
    '4. Dönem',
    '5. Dönem',
    '6. Dönem',
    '7. Dönem',
    '8. Dönem',
    'Hazırlık',
    'Yüksek Lisans',
    'Doktora',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.talepDersAdi != null) {
      _dersCtrl.text = widget.talepDersAdi!;
    }
  }

  @override
  void dispose() {
    _baslikCtrl.dispose();
    _dersCtrl.dispose();
    _bolumCtrl.dispose();
    _universitiCtrl.dispose();
    _aciklamaCtrl.dispose();
    _fiyatCtrl.dispose();
    _etiketCtrl.dispose();
    _icerikCtrl.dispose();
    super.dispose();
  }

  // ── Metin/Resim Modu Görsel Seçimi ─────────────────────────
  Future<void> _metinResimEkle() async {
    if (_metinResimleri.length >= 20) {
      _snackbar('En fazla 20 görsel ekleyebilirsiniz.');
      return;
    }
    final picker = ImagePicker();
    final remaining = 20 - _metinResimleri.length;
    final xFiles = await picker.pickMultiImage(
      maxWidth: 1400,
      imageQuality: 85,
    );
    if (xFiles.isEmpty) return;
    final toAdd = xFiles.take(remaining).toList();
    setState(() {
      _metinResimleri.addAll(toAdd.map((x) => File(x.path)));
    });
    if (xFiles.length > remaining) {
      _snackbar('En fazla 20 görsel ekleyebilirsiniz. $remaining görsel eklendi.');
    }
  }

  // ── PDF Seçimi ──────────────────────────────────
  Future<void> _pdfSec() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      final dosya = result.files.first;
      if (dosya.path == null) return;
      setState(() {
        _pdfDosyasi = File(dosya.path!);
        _pdfAdi = dosya.name;
      });
    } catch (e) {
      _snackbar('PDF seçilirken hata oluştu.', isHata: true);
    }
  }

  // ── Kapak Resmi Seçimi ─────────────────────────
  Future<void> _kapakSec() async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 80,
    );
    if (xFile == null) return;
    setState(() => _kapakResmi = File(xFile.path));
  }

  // ── Etiket Ekle ────────────────────────────────
  void _etiketEkle() {
    final etiket = _etiketCtrl.text.trim();
    if (etiket.isEmpty || _etiketler.contains(etiket)) return;
    if (_etiketler.length >= 8) {
      _snackbar('En fazla 8 etiket ekleyebilirsiniz.');
      return;
    }
    setState(() {
      _etiketler.add(etiket);
      _etiketCtrl.clear();
    });
  }

  // ── Yükleme ────────────────────────────────────
  Future<void> _previewResimEkle() async {
    if (_previewResimler.length >= 5) {
      _snackbar('En fazla 5 önizleme görseli ekleyebilirsiniz.');
      return;
    }
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1400,
      imageQuality: 85,
    );
    if (xFile == null) return;
    setState(() => _previewResimler.add(File(xFile.path)));
  }

  Future<void> _paylas() async {
    if (!_formKey.currentState!.validate()) return;

    if (_notTuru == 'pdf') {
      if (_pdfDosyasi == null) {
        _snackbar('Lütfen bir PDF dosyası seçin.', isHata: true);
        return;
      }
      if (_paylasimTuru == 'satis' && _previewResimler.isEmpty) {
        _snackbar('Satış notunda en az 1 önizleme görseli zorunludur.',
            isHata: true);
        return;
      }
    } else {
      if (_icerikCtrl.text.trim().isEmpty && _metinResimleri.isEmpty) {
        _snackbar('Lütfen bir metin yazın veya en az 1 fotoğraf ekleyin.', isHata: true);
        return;
      }
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _snackbar('Oturum süreniz dolmuş. Lütfen tekrar giriş yapın.',
          isHata: true);
      return;
    }

    setState(() {
      _yukleniyor = true;
      _ilerleme = 0;
    });

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final userData = userDoc.data();
      final userAd =
          '${userData?['ad'] ?? ''} ${userData?['soyad'] ?? ''}'
                      .trim()
                      .isEmpty
              ? 'Kullanıcı'
              : '${userData?['ad'] ?? ''} ${userData?['soyad'] ?? ''}'.trim();
      final userPhotoUrl = userData?['profilResmiUrl'] as String? ?? '';

      final baseMetadata = {
        'userId': user.uid,
        'userAd': userAd,
        'userPhotoUrl': userPhotoUrl,
        'baslik': _baslikCtrl.text.trim(),
        'ders': _dersCtrl.text.trim(),
        'bolum': _bolumCtrl.text.trim(),
        'universite': _universitiCtrl.text.trim(),
        'donem': _seciliDonem,
        'aciklama': _aciklamaCtrl.text.trim(),
        'etiketler': _etiketler,
        'paylasimTuru': _paylasimTuru,
        if (_paylasimTuru == 'satis' && _fiyatCtrl.text.isNotEmpty)
          'fiyat':
              double.tryParse(_fiyatCtrl.text.replaceAll(',', '.')) ?? 0.0,
        'sayfaSayisi': 0,
        'talepSayisi': 0,
      };

      String noteId;
      if (_notTuru == 'pdf') {
        noteId = await NoteService.instance.notYukle(
          pdfDosyasi: _pdfDosyasi!,
          kapakResmi: _kapakResmi,
          previewResimler: _previewResimler,
          metadata: baseMetadata,
          onIlerleme: (p) => setState(() => _ilerleme = p),
        );
      } else {
        noteId = await NoteService.instance.metinNotuPaylas(
          resimler: _metinResimleri,
          metadata: {
            ...baseMetadata,
            'icerik': _icerikCtrl.text.trim(),
          },
          onIlerleme: (p) => setState(() => _ilerleme = p),
        );
      }

      // Bir not talebini karşılıyorsa güncelle + bildirim gönder
      if (widget.talepId != null && widget.talepRequesterId != null) {
        await NoteRequestService.instance.talepKarsilandi(
          talepId: widget.talepId!,
          requesterId: widget.talepRequesterId!,
          noteId: noteId,
          karsilayanUserId: user.uid,
        );
      }

      if (!mounted) return;
      _snackbar(widget.talepId != null
          ? 'Not yüklendi ve talep karşılandı! 🎉'
          : 'Notunuz başarıyla paylaşıldı! 🎉');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      _snackbar('Yükleme başarısız: ${e.toString()}', isHata: true);
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  void _snackbar(String mesaj, {bool isHata = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mesaj),
        backgroundColor: isHata ? AppColors.error : AppColors.success,
      ),
    );
  }

  // ── Build ─────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Text(
          widget.talepId != null ? 'Talebi Karşıla' : 'Not Paylaş',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
      ),
      body: Stack(
        children: [
          Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Not Tipi Seçici ─────────────
                  _buildSection(
                    baslik: 'Not Tipi',
                    icon: Icons.swap_horiz_rounded,
                    child: _NotTuruSecici(
                      secili: _notTuru,
                      onChange: (v) => setState(() => _notTuru = v),
                    ),
                  ),

                  // ═══════════════════════════════════════════════════════════
                  // PDF MODU
                  // ═══════════════════════════════════════════════════════════
                  if (_notTuru == 'pdf') ...[
                    _buildSection(
                      baslik: 'PDF Dosyası *',
                      icon: Icons.picture_as_pdf_rounded,
                      child: _PdfPicker(pdfAdi: _pdfAdi, onTap: _pdfSec),
                    ),
                    _buildSection(
                      baslik: 'Kapak Resmi (İsteğe Bağlı)',
                      icon: Icons.image_rounded,
                      child: _KapakPicker(
                        kapakResmi: _kapakResmi,
                        onTap: _kapakSec,
                        onRemove: () => setState(() => _kapakResmi = null),
                      ),
                    ),
                  ],

                  // ═══════════════════════════════════════════════════════════
                  // METİN MODU — İçerik + Görseller
                  // ═══════════════════════════════════════════════════════════
                  if (_notTuru == 'metin') ...[
                    // Bilgi banner'ı
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE9FE),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: const Color(0xFF8B5CF6)
                                .withValues(alpha: 0.35)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.photo_camera_rounded,
                              size: 18, color: Color(0xFF7C3AED)),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Defterin veya kitabının fotoğrafını çekip doğrudan yükleyebilirsin. PDF zorunlu değil — en fazla 20 görsel ekleyebilirsin.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF5B21B6),
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildSection(
                      baslik: 'Fotoğraflar / Görseller (maks 20)',
                      icon: Icons.photo_camera_rounded,
                      child: _MetinResimAlani(
                        resimler: _metinResimleri,
                        onEkle: _metinResimEkle,
                        onSil: (i) =>
                            setState(() => _metinResimleri.removeAt(i)),
                      ),
                    ),
                    _buildSection(
                      baslik: 'Açıklama / Metin (İsteğe Bağlı)',
                      icon: Icons.edit_note_rounded,
                      child: _MetinIcerikAlani(controller: _icerikCtrl),
                    ),
                  ],

                  // ── Temel Bilgiler (her iki modda ortak) ──
                  _buildSection(
                    baslik: 'Temel Bilgiler',
                    icon: Icons.info_outline_rounded,
                    child: Column(
                      children: [
                        AppTextField(
                          controller: _baslikCtrl,
                          label: 'Not Başlığı *',
                          prefixIcon: Icons.title_rounded,
                          textInputAction: TextInputAction.next,
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Başlık zorunludur'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _dersCtrl,
                          label: 'Ders Adı *',
                          prefixIcon: Icons.menu_book_rounded,
                          textInputAction: TextInputAction.next,
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Ders adı zorunludur'
                              : null,
                        ),
                        const SizedBox(height: 12),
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
                          controller: _universitiCtrl,
                          label: 'Üniversite *',
                          prefixIcon: Icons.account_balance_rounded,
                          textInputAction: TextInputAction.next,
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Üniversite zorunludur'
                              : null,
                        ),
                      ],
                    ),
                  ),

                  // ── Dönem Seçici ────────────────
                  _buildSection(
                    baslik: 'Dönem',
                    icon: Icons.calendar_month_rounded,
                    child: _DonemSecici(
                      donemler: _donemler,
                      secili: _seciliDonem,
                      onChange: (v) => setState(() => _seciliDonem = v),
                    ),
                  ),

                  // ── Açıklama ────────────────────
                  _buildSection(
                    baslik: 'Açıklama',
                    icon: Icons.notes_rounded,
                    child: TextField(
                      controller: _aciklamaCtrl,
                      maxLines: 4,
                      minLines: 3,
                      style: const TextStyle(
                          fontSize: 14, color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Notlar hakkında kısa bir açıklama...',
                        hintStyle: const TextStyle(
                            fontSize: 13, color: AppColors.textMuted),
                        prefixIcon: const Icon(Icons.edit_note_rounded,
                            size: 20, color: AppColors.textMuted),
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
                      ),
                    ),
                  ),

                  // ── Paylaşım Türü ───────────────
                  _buildSection(
                    baslik: 'Paylaşım Türü *',
                    icon: Icons.swap_horiz_rounded,
                    child: _PaylasimTuruSecici(
                      secili: _paylasimTuru,
                      onChange: (v) => setState(() => _paylasimTuru = v),
                    ),
                  ),

                  // ── Metin Satış: Nasıl Çalışır Bilgisi ──────
                  if (_notTuru == 'metin' && _paylasimTuru == 'satis') ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 20),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.info_outline_rounded,
                                  size: 16, color: Color(0xFF92400E)),
                              SizedBox(width: 8),
                              Text(
                                'Ücretli fotoğraflı not nasıl çalışır?',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF92400E),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 10),
                          Text(
                            '🔍  Sadece ilk fotoğraf herkese önizleme olarak gösterilir.\n'
                            '🔒  Geri kalan tüm fotoğraflar kilitli kalır.\n'
                            '📩  Alıcı "Talep Oluştur" butonuna basar ve seninle mesajlaşır.\n'
                            '💸  Ödemeyi aldıktan sonra talebi onaylarsın.\n'
                            '✅  Onay sonrası alıcı tüm fotoğraflara erişir.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF92400E),
                              height: 1.65,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // ── Önizleme Görselleri (sadece PDF satış) ──
                  if (_notTuru == 'pdf' && _paylasimTuru == 'satis') ...[
                    _buildSection(
                      baslik: 'Önizleme Görselleri * (1-5 adet)',
                      icon: Icons.photo_library_rounded,
                      child: _PreviewResimlerAlani(
                        resimler: _previewResimler,
                        onEkle: _previewResimEkle,
                        onSil: (i) =>
                            setState(() => _previewResimler.removeAt(i)),
                      ),
                    ),
                  ],

                  // ── Fiyat (Satış seçiliyse) ─────
                  if (_paylasimTuru == 'satis') ...[
                    _buildSection(
                      baslik: 'Fiyat (₺)',
                      icon: Icons.attach_money_rounded,
                      child: AppTextField(
                        controller: _fiyatCtrl,
                        label: 'Örn: 25',
                        prefixIcon: Icons.currency_lira_rounded,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9,.]')),
                        ],
                        validator: (_paylasimTuru == 'satis')
                            ? (v) {
                                if (v == null || v.trim().isEmpty) {
                                  return 'Fiyat zorunludur';
                                }
                                final f = double.tryParse(
                                    v.replaceAll(',', '.'));
                                if (f == null || f <= 0) {
                                  return 'Geçerli bir fiyat giriniz';
                                }
                                return null;
                              }
                            : null,
                      ),
                    ),
                  ],

                  // ── Etiketler ───────────────────
                  _buildSection(
                    baslik: 'Etiketler',
                    icon: Icons.label_outline_rounded,
                    child: _EtiketAlani(
                      controller: _etiketCtrl,
                      etiketler: _etiketler,
                      onEkle: _etiketEkle,
                      onSil: (e) => setState(() => _etiketler.remove(e)),
                    ),
                  ),

                  const SizedBox(height: 8),

                  // ── Paylaş Butonu ───────────────
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: _yukleniyor ? null : _paylas,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            AppColors.accent.withValues(alpha: 0.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      icon: Icon(
                        _notTuru == 'metin'
                            ? Icons.photo_library_rounded
                            : Icons.upload_rounded,
                        size: 20,
                      ),
                      label: Text(
                        _notTuru == 'metin' ? 'Fotoğrafları Paylaş' : 'Notu Paylaş',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Yükleme Overlay ─────────────────────
          if (_yukleniyor) _YuklemeOverlay(ilerleme: _ilerleme),
        ],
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
              Icon(icon, size: 16, color: AppColors.accent),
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

// ── Not Tipi Seçici (PDF / Metin+Görsel) ─────────────────────────────────────

class _NotTuruSecici extends StatelessWidget {
  final String secili;
  final ValueChanged<String> onChange;
  const _NotTuruSecici({required this.secili, required this.onChange});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _TurKarti(
            label: 'PDF Notu',
            altBaslik: 'PDF dosyası yükle',
            icon: Icons.picture_as_pdf_rounded,
            renk: AppColors.accent,
            secili: secili == 'pdf',
            onTap: () => onChange('pdf'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _TurKarti(
            label: 'Fotoğraf / Resim',
            altBaslik: 'Defter fotoğrafı veya görsel',
            icon: Icons.photo_camera_rounded,
            renk: const Color(0xFF8B5CF6),
            secili: secili == 'metin',
            onTap: () => onChange('metin'),
          ),
        ),
      ],
    );
  }
}

// ── Metin İçerik Alanı ───────────────────────────────────────────────────────

class _MetinIcerikAlani extends StatelessWidget {
  final TextEditingController controller;
  const _MetinIcerikAlani({required this.controller});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      maxLines: 8,
      minLines: 5,
      maxLength: 2000,
      style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
      decoration: InputDecoration(
        hintText:
            'Ek açıklama, formül veya not eklemek istersen buraya yaz (isteğe bağlı)...',
        hintStyle:
            const TextStyle(fontSize: 13, color: AppColors.textMuted),
        filled: true,
        fillColor: AppColors.surfaceSecondary,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: AppColors.accent, width: 1.5),
        ),
        counterStyle:
            const TextStyle(fontSize: 11, color: AppColors.textMuted),
      ),
    );
  }
}

// ── Metin Notu Görsel Alanı (maks 4) ─────────────────────────────────────────

class _MetinResimAlani extends StatelessWidget {
  final List<File> resimler;
  final VoidCallback onEkle;
  final ValueChanged<int> onSil;
  const _MetinResimAlani(
      {required this.resimler,
      required this.onEkle,
      required this.onSil});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 110,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          ...resimler.asMap().entries.map((e) => _MetinResimThumb(
                file: e.value,
                onSil: () => onSil(e.key),
              )),
          if (resimler.length < 20)
            GestureDetector(
              onTap: onEkle,
              child: Container(
                width: 90,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSecondary,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: AppColors.border, style: BorderStyle.solid),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.add_photo_alternate_rounded,
                        color: AppColors.accent, size: 28),
                    const SizedBox(height: 4),
                    Text(
                      resimler.isEmpty
                          ? 'Fotoğraf\nEkle'
                          : 'Daha Fazla',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.accent)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MetinResimThumb extends StatelessWidget {
  final File file;
  final VoidCallback onSil;
  const _MetinResimThumb({required this.file, required this.onSil});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          width: 90,
          height: 110,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            image: DecorationImage(
              image: FileImage(file),
              fit: BoxFit.cover,
            ),
          ),
        ),
        Positioned(
          top: 4,
          right: 12,
          child: GestureDetector(
            onTap: onSil,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close_rounded,
                  color: Colors.white, size: 13),
            ),
          ),
        ),
      ],
    );
  }
}

// ── PDF Seçici ────────────────────────────────────────────────────────────────

class _PdfPicker extends StatelessWidget {
  final String? pdfAdi;
  final VoidCallback onTap;
  const _PdfPicker({this.pdfAdi, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bool secildi = pdfAdi != null;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: secildi ? AppColors.accentSoft : AppColors.surfaceSecondary,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: secildi ? AppColors.accent : AppColors.border,
            width: secildi ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: secildi
                    ? AppColors.accent
                    : AppColors.textMuted.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                secildi
                    ? Icons.picture_as_pdf_rounded
                    : Icons.upload_file_rounded,
                color: secildi ? Colors.white : AppColors.textMuted,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    secildi ? pdfAdi! : 'PDF Dosyası Seç',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          secildi ? FontWeight.w600 : FontWeight.w500,
                      color: secildi
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!secildi) ...[
                    const SizedBox(height: 2),
                    const Text(
                      'Dokunarak PDF seçin',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              secildi ? Icons.check_circle_rounded : Icons.arrow_forward_ios_rounded,
              color: secildi ? AppColors.success : AppColors.textMuted,
              size: secildi ? 22 : 16,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Kapak Resmi Seçici ────────────────────────────────────────────────────────

class _KapakPicker extends StatelessWidget {
  final File? kapakResmi;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  const _KapakPicker(
      {this.kapakResmi, required this.onTap, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    if (kapakResmi != null) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(
              kapakResmi!,
              height: 140,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close_rounded,
                    color: Colors.white, size: 16),
              ),
            ),
          ),
        ],
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 100,
        decoration: BoxDecoration(
          color: AppColors.surfaceSecondary,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border, style: BorderStyle.solid),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_photo_alternate_rounded,
                color: AppColors.textMuted, size: 32),
            SizedBox(height: 6),
            Text(
              'Kapak resmi ekle (isteğe bağlı)',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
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
            fontSize: 14,
            color: AppColors.textPrimary,
          ),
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

// ── Paylaşım Türü Seçici ──────────────────────────────────────────────────────

class _PaylasimTuruSecici extends StatelessWidget {
  final String secili;
  final ValueChanged<String> onChange;
  const _PaylasimTuruSecici(
      {required this.secili, required this.onChange});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _TurKarti(
            label: 'Bağış',
            altBaslik: 'Ücretsiz paylaş',
            icon: Icons.volunteer_activism_rounded,
            renk: const Color(0xFF10B981),
            secili: secili == 'bagis',
            onTap: () => onChange('bagis'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _TurKarti(
            label: 'Satış',
            altBaslik: 'Fiyat belirle',
            icon: Icons.sell_rounded,
            renk: const Color(0xFFF59E0B),
            secili: secili == 'satis',
            onTap: () => onChange('satis'),
          ),
        ),
      ],
    );
  }
}

class _TurKarti extends StatelessWidget {
  final String label;
  final String altBaslik;
  final IconData icon;
  final Color renk;
  final bool secili;
  final VoidCallback onTap;
  const _TurKarti({
    required this.label,
    required this.altBaslik,
    required this.icon,
    required this.renk,
    required this.secili,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: secili ? renk.withOpacity(0.1) : AppColors.surfaceSecondary,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: secili ? renk : AppColors.border,
            width: secili ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: secili ? renk : AppColors.textMuted, size: 28),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: secili ? renk : AppColors.textSecondary,
              ),
            ),
            Text(
              altBaslik,
              style: TextStyle(
                fontSize: 11,
                color: secili ? renk.withOpacity(0.8) : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Etiket Alanı ──────────────────────────────────────────────────────────────

class _EtiketAlani extends StatelessWidget {
  final TextEditingController controller;
  final List<String> etiketler;
  final VoidCallback onEkle;
  final ValueChanged<String> onSil;
  const _EtiketAlani({
    required this.controller,
    required this.etiketler,
    required this.onEkle,
    required this.onSil,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                style: const TextStyle(
                    fontSize: 14, color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Etiket ekle (örn: matematik)',
                  hintStyle: const TextStyle(
                      fontSize: 13, color: AppColors.textMuted),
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
                    borderSide: const BorderSide(
                        color: AppColors.accent, width: 1.5),
                  ),
                ),
                onSubmitted: (_) => onEkle(),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onEkle,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.add_rounded,
                    color: Colors.white, size: 22),
              ),
            ),
          ],
        ),
        if (etiketler.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: etiketler
                .map(
                  (e) => Chip(
                    label: Text(
                      '#$e',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.accent),
                    ),
                    backgroundColor: AppColors.accentSoft,
                    deleteIcon: const Icon(Icons.close_rounded,
                        size: 14, color: AppColors.accent),
                    onDeleted: () => onSil(e),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }
}

// ── Önizleme Görselleri Alanı ─────────────────────────────────────────────────

class _PreviewResimlerAlani extends StatelessWidget {
  final List<File> resimler;
  final VoidCallback onEkle;
  final ValueChanged<int> onSil;
  const _PreviewResimlerAlani({
    required this.resimler,
    required this.onEkle,
    required this.onSil,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.4)),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 16, color: Color(0xFF92400E)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Notunun ilk 2-3 sayfasının fotoğrafını çek veya ekran görüntüsü ekle. Alıcılar bunları önizleme olarak görecek.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF92400E),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 120,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              // Mevcut görseller
              ...resimler.asMap().entries.map((e) => _PreviewThumb(
                    file: e.value,
                    onSil: () => onSil(e.key),
                  )),
              // Ekle butonu (max 5)
              if (resimler.length < 5)
                GestureDetector(
                  onTap: onEkle,
                  child: Container(
                    width: 90,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSecondary,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppColors.border, style: BorderStyle.solid),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_rounded,
                            color: AppColors.accent, size: 28),
                        SizedBox(height: 4),
                        Text(
                          'Ekle',
                          style: TextStyle(
                              fontSize: 11, color: AppColors.accent),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PreviewThumb extends StatelessWidget {
  final File file;
  final VoidCallback onSil;
  const _PreviewThumb({required this.file, required this.onSil});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          width: 90,
          height: 120,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            image: DecorationImage(
              image: FileImage(file),
              fit: BoxFit.cover,
            ),
          ),
        ),
        Positioned(
          top: 4,
          right: 12,
          child: GestureDetector(
            onTap: onSil,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.65),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close_rounded,
                  color: Colors.white, size: 13),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Yükleme Overlay ───────────────────────────────────────────────────────────

class _YuklemeOverlay extends StatelessWidget {
  final double ilerleme;
  const _YuklemeOverlay({required this.ilerleme});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withOpacity(0.55),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 40),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_upload_rounded,
                  size: 48, color: AppColors.accent),
              const SizedBox(height: 16),
              const Text(
                'Notunuz yükleniyor...',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 20),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: ilerleme,
                  minHeight: 8,
                  backgroundColor: AppColors.accentSoft,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(AppColors.accent),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '%${(ilerleme * 100).toInt()}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
