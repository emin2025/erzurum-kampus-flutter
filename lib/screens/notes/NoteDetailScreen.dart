import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'Note.dart';
import 'NoteEditScreen.dart';
import 'NoteRequestsScreen.dart';
import 'NoteService.dart';

const _kNoteWebBase = 'https://etucampusapp.web.app/note';

class NoteDetailScreen extends StatefulWidget {
  final Note note;
  final String? currentUserId;

  const NoteDetailScreen({
    super.key,
    required this.note,
    required this.currentUserId,
  });

  @override
  State<NoteDetailScreen> createState() => _NoteDetailScreenState();
}

class _NoteDetailScreenState extends State<NoteDetailScreen> {
  final _service = NoteService.instance;

  bool _begendim = false;
  bool _begeniYukleniyor = true;
  bool _islemYapiliyor = false;

  late int _begeniSayisi;
  late int _talepSayisi;

  // PDF notlar için StreamBuilder tabanlı talep takibi
  Stream<String?>? _talepDurumStream;

  // Metin notlar için state tabanlı talep takibi (galeri kilidi için de kullanılır)
  String? _talepDurum;
  StreamSubscription<String?>? _talepSub;

  // Değerlendirme
  bool _degerlendirdiMi = false;
  bool _degerlendirmeYukleniyor = false;

  @override
  void initState() {
    super.initState();
    _begeniSayisi = widget.note.begeniSayisi;
    _talepSayisi = widget.note.talepSayisi;
    _begeniDurumYukle();
    _degerlendirmeDurumYukle();

    // Alıcı ise talep durumunu dinle
    final isOwner = widget.currentUserId == widget.note.userId;
    if (!isOwner && !widget.note.isFree && widget.currentUserId != null) {
      final stream = _service.talepDurumStream(widget.note.id);
      if (widget.note.isMetin) {
        // Metin notlar: galeri kilidini de kontrol etmek için state subscription
        _talepSub = stream.listen((d) {
          if (mounted) setState(() => _talepDurum = d);
        });
      } else {
        // PDF notlar: mevcut StreamBuilder yaklaşımı
        _talepDurumStream = stream;
      }
    }
  }

  @override
  void dispose() {
    _talepSub?.cancel();
    super.dispose();
  }

  Future<void> _degerlendirmeDurumYukle() async {
    if (widget.currentUserId == null) return;
    if (widget.note.isFree) return; // ücretsiz notlar değerlendirilmez
    final yapildi = await _service.degerlendirmeKontrol(widget.note.id);
    if (mounted) setState(() => _degerlendirdiMi = yapildi);
  }

  Future<void> _begeniDurumYukle() async {
    final durum = await _service.begeniKontrol(widget.note.id);
    if (mounted) {
      setState(() {
        _begendim = durum;
        _begeniYukleniyor = false;
      });
    }
  }

  Future<void> _begeniToggle() async {
    if (widget.currentUserId == null) {
      _snackbar('Beğenmek için giriş yapmalısınız.');
      return;
    }
    final yeni = await _service.begeniToggle(widget.note.id);
    if (mounted) {
      setState(() {
        _begendim = yeni;
        _begeniSayisi += yeni ? 1 : -1;
      });
    }
  }

  Future<void> _pdfAc() async {
    setState(() => _islemYapiliyor = true);
    try {
      final url = await _service.tamPdfUrlGetir(widget.note.id);
      if (url == null || url.isEmpty) {
        _snackbar('PDF erişimi sağlanamadı.', isHata: true);
        return;
      }
      await _service.indirmeSayisiArttir(widget.note.id);
      final uri = Uri.parse(url);
      // externalApplication → iOS'ta Safari, Android'de Chrome açar (PDF uyumlu)
      bool opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        // Fallback: platformDefault (in-app WebView veya tarayıcı)
        opened = await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
      if (!opened && mounted) {
        _snackbar('PDF açılamadı. Tarayıcınızı kontrol edin.', isHata: true);
      }
    } catch (e) {
      if (mounted) _snackbar('PDF açılırken bir hata oluştu.', isHata: true);
    } finally {
      if (mounted) setState(() => _islemYapiliyor = false);
    }
  }

  Future<void> _talepOlustur() async {
    if (widget.currentUserId == null) {
      _snackbar('Talep oluşturmak için giriş yapmalısınız.');
      return;
    }
    setState(() => _islemYapiliyor = true);
    try {
      await _service.talepOlustur(widget.note.id);
      if (mounted) {
        setState(() => _talepSayisi++);
        _snackbar('Talebiniz oluşturuldu! Satıcının onayını bekleyin.');
      }
    } catch (e) {
      _snackbar('Talep oluşturulamadı.', isHata: true);
    } finally {
      if (mounted) setState(() => _islemYapiliyor = false);
    }
  }

  Future<void> _saticiIleIletisim() async {
    if (widget.currentUserId == null) {
      _snackbar('Giriş yapmalısınız.');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(hedefUserId: widget.note.userId),
      ),
    );
  }

  Future<void> _notSil() async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Notu Sil'),
        content: const Text('Bu notu silmek istediğinize emin misiniz?'),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('İptal',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (onay != true) return;
    await _service.notSil(widget.note.id);
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _degerlendirmeDiyalogu(Note note) async {
    int seciliYildiz = 5;
    final yorumCtrl = TextEditingController();

    final onay = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Bu notu değerlendir',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary),
              ),
              const SizedBox(height: 4),
              const Text(
                'Deneyimini paylaş, diğer öğrencilere yardımcı ol.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 20),
              // Yıldız seçici
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final filled = i < seciliYildiz;
                  return GestureDetector(
                    onTap: () => setS(() => seciliYildiz = i + 1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        filled ? Icons.star_rounded : Icons.star_border_rounded,
                        size: 40,
                        color: filled
                            ? const Color(0xFFF59E0B)
                            : AppColors.textMuted,
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 6),
              Center(
                child: Text(
                  _yildizEtiketi(seciliYildiz),
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: yorumCtrl,
                maxLines: 3,
                maxLength: 300,
                style: const TextStyle(
                    fontSize: 14, color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Yorum ekle (isteğe bağlı)…',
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
                    borderSide:
                        const BorderSide(color: AppColors.accent, width: 1.5),
                  ),
                  counterStyle: const TextStyle(
                      fontSize: 11, color: AppColors.textMuted),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  child: const Text('Değerlendirmeyi Gönder',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (onay != true || !mounted) return;

    setState(() => _degerlendirmeYukleniyor = true);
    try {
      await _service.degerlendirmeYap(
        noteId: note.id,
        sellerUid: note.userId,
        yildiz: seciliYildiz,
        yorum: yorumCtrl.text.trim(),
      );
      if (mounted) {
        setState(() => _degerlendirdiMi = true);
        _snackbar('Değerlendirmeniz için teşekkürler! 🌟');
      }
    } catch (e) {
      if (mounted) _snackbar('Değerlendirme gönderilemedi.', isHata: true);
    } finally {
      yorumCtrl.dispose();
      if (mounted) setState(() => _degerlendirmeYukleniyor = false);
    }
  }

  String _yildizEtiketi(int yildiz) {
    switch (yildiz) {
      case 1: return 'Çok Kötü';
      case 2: return 'Kötü';
      case 3: return 'Orta';
      case 4: return 'İyi';
      case 5: return 'Mükemmel!';
      default: return '';
    }
  }

  Future<void> _uyusmazlikDiyalogu(Note note) async {
    String? secilenSebep;
    final aciklamaCtrl = TextEditingController();

    const sebepler = [
      'Ödeme yaptım ama erişim verilmedi',
      'Not içeriği beklentimi karşılamadı / yanıltıcıydı',
      'Satıcı iletişime geçmedi / yanıt vermedi',
      'Satıcı ödemeyi alıp talebi reddetti',
      'Diğer',
    ];

    final onay = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.gavel_rounded, color: AppColors.error, size: 22),
              SizedBox(width: 8),
              Text('Uyuşmazlık Bildir',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Bildirimlerin uygulama ekibi tarafından incelenir. '
                    'Çok sayıda uyuşmazlık alan satıcılar uyarılır veya askıya alınır.',
                    style: TextStyle(
                        fontSize: 12,
                        color: AppColors.accent,
                        height: 1.4),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Sorun nedir?',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary)),
                const SizedBox(height: 8),
                ...sebepler.map((s) => RadioListTile<String>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      title: Text(s,
                          style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textPrimary)),
                      value: s,
                      groupValue: secilenSebep,
                      activeColor: AppColors.error,
                      onChanged: (v) => setS(() => secilenSebep = v),
                    )),
                const SizedBox(height: 12),
                TextField(
                  controller: aciklamaCtrl,
                  maxLines: 3,
                  maxLength: 500,
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Ek açıklama (isteğe bağlı)…',
                    hintStyle: const TextStyle(
                        fontSize: 12, color: AppColors.textMuted),
                    filled: true,
                    fillColor: AppColors.surfaceSecondary,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    counterStyle: const TextStyle(
                        fontSize: 11, color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal',
                  style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: secilenSebep == null
                  ? null
                  : () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    AppColors.error.withValues(alpha: 0.4),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: const Text('Gönder'),
            ),
          ],
        ),
      ),
    );

    if (onay != true || secilenSebep == null) return;

    try {
      await _service.uyusmazlikBildir(
        noteId: note.id,
        sellerUid: note.userId,
        sebep: secilenSebep!,
        aciklama: aciklamaCtrl.text.trim(),
      );
      if (!mounted) return;
      _snackbar(
          'Uyuşmazlık bildiriminiz iletildi. Ekibimiz inceleyecek.');
    } catch (e) {
      if (mounted) _snackbar('Bildirim gönderilemedi.', isHata: true);
    } finally {
      aciklamaCtrl.dispose();
    }
  }

  Future<void> _sikayetDiyalogu(Note note) async {
    if (widget.currentUserId == null) {
      _snackbar('Şikayet etmek için giriş yapmalısınız.');
      return;
    }
    final zatenSikayet = await _service.sikayetKontrol(note.id);
    if (!mounted) return;
    if (zatenSikayet) {
      _snackbar('Bu notu daha önce şikayet ettiniz.');
      return;
    }

    String? secilenSebep;
    const sebepler = [
      'Uygunsuz içerik',
      'Telif hakkı ihlali',
      'Yanıltıcı bilgi',
      'Spam / reklam',
      'Diğer',
    ];

    final onay = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.flag_rounded, color: AppColors.error, size: 22),
              SizedBox(width: 8),
              Text('Şikayet Et',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Şikayet sebebini seçin:',
                  style: TextStyle(
                      fontSize: 13, color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              ...sebepler.map((s) => RadioListTile<String>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(s,
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.textPrimary)),
                    value: s,
                    groupValue: secilenSebep,
                    activeColor: AppColors.error,
                    onChanged: (v) => setS(() => secilenSebep = v),
                  )),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal',
                  style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: secilenSebep == null
                  ? null
                  : () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: const Text('Gönder'),
            ),
          ],
        ),
      ),
    );

    if (onay != true || secilenSebep == null) return;
    final basarili = await _service.sikayetEt(note.id, secilenSebep!);
    if (!mounted) return;
    _snackbar(basarili
        ? 'Şikayetiniz iletildi. Teşekkürler.'
        : 'Bu notu zaten şikayet ettiniz.');
  }

  void _snackbar(String mesaj, {bool isHata = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(mesaj),
      backgroundColor: isHata ? AppColors.error : AppColors.success,
    ));
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    final isOwner = widget.currentUserId == note.userId;
    final tarih = note.timestamp != null
        ? DateFormat('d MMMM y', 'tr_TR').format(note.timestamp!)
        : null;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(note, isOwner),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Metin Notu: Resim Galerisi ───────
                if (note.isMetin && note.resimler.isNotEmpty) ...[
                  _MetinResimGaleri(
                    resimler: note.resimler,
                    isLocked: !isOwner && !note.isFree && _talepDurum != 'onaylandi',
                  ),
                  const SizedBox(height: 12),
                ],

                // ── Satıcı: alıcı görünümü uyarısı ──
                if (note.isMetin && isOwner && !note.isFree && note.resimler.length > 1) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE9FE),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: const Color(0xFF8B5CF6)
                                .withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.visibility_rounded,
                              size: 15, color: Color(0xFF7C3AED)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Alıcılar sadece 1. fotoğrafı önizleme olarak görür. '
                              'Kalan ${note.resimler.length - 1} fotoğraf kilitlidir.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF5B21B6),
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // ── Metin Notu: İçerik ───────────────
                if (note.isMetin &&
                    note.icerik != null &&
                    note.icerik!.isNotEmpty) ...[
                  _ContentCard(
                    title: 'İçerik',
                    icon: Icons.edit_note_rounded,
                    child: SelectableText(
                      note.icerik!,
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                        height: 1.65,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // ── PDF Önizleme Galerisi (satış PDF notu) ──
                if (!note.isMetin &&
                    !note.isFree &&
                    note.previewResimler.isNotEmpty) ...[
                  _PreviewGaleri(resimler: note.previewResimler),
                  const SizedBox(height: 12),
                ],

                // ── Temel Bilgiler ───────────────────
                _InfoCard(note: note, tarih: tarih),
                const SizedBox(height: 12),

                // ── Paylaşan kişi ────────────────────
                _UploaderCard(
                  note: note,
                  isOwner: isOwner,
                  onMesajTap: _saticiIleIletisim,
                ),
                const SizedBox(height: 12),

                // ── Açıklama ─────────────────────────
                if (note.aciklama.isNotEmpty) ...[
                  _ContentCard(
                    title: 'Açıklama',
                    icon: Icons.notes_rounded,
                    child: Text(
                      note.aciklama,
                      style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textPrimary,
                          height: 1.6),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // ── Etiketler ────────────────────────
                if (note.etiketler.isNotEmpty) ...[
                  _ContentCard(
                    title: 'Etiketler',
                    icon: Icons.label_rounded,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: note.etiketler
                          .map((e) => _EtiketChip(etiket: e))
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // ── Alıcı Değerlendirmeleri ──────────
                if (!note.isFree && note.degerlendirmeSayisi > 0) ...[
                  _DegerlendirmeListesi(
                    noteId: note.id,
                    ort: note.degerlendirmeOrt,
                    sayi: note.degerlendirmeSayisi,
                    service: _service,
                  ),
                  const SizedBox(height: 12),
                ],

                // ── İstatistikler ────────────────────
                _StatsCard(
                  indirmeSayisi: note.indirmeSayisi,
                  begeniSayisi: _begeniSayisi,
                  talepSayisi: _talepSayisi,
                  begendim: _begendim,
                  begeniYukleniyor: _begeniYukleniyor,
                  onBegeni: _begeniToggle,
                ),
                const SizedBox(height: 20),

                // ── Ana Aksiyon Alanı ────────────────
                _buildAksiyonAlani(note, isOwner),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Aksiyon alanı (role'e ve duruma göre değişir) ─────────────────────────

  Widget _buildAksiyonAlani(Note note, bool isOwner) {
    // ── METİN NOTU ─────────────────────────────────────────────────────────────
    if (note.isMetin) {
      // Sahip + ücretsiz → gösterilecek bir şey yok
      if (isOwner && note.isFree) return const SizedBox.shrink();

      // Sahip + ücretli → talepleri yönet
      if (isOwner && !note.isFree) {
        return _AksiyonPadding(
          child: Column(
            children: [
              _TalepSayacBanner(sayi: _talepSayisi),
              const SizedBox(height: 12),
              _PrimaryButton(
                label: 'Talepleri Yönet',
                icon: Icons.people_alt_rounded,
                renk: AppColors.primary,
                yukleniyor: false,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => NoteRequestsScreen(note: note)),
                ),
              ),
            ],
          ),
        );
      }

      // Alıcı + ücretsiz → hiçbir şey yok
      if (note.isFree) return const SizedBox.shrink();

      // Alıcı + ücretli → talep akışı
      if (widget.currentUserId == null) {
        return _AksiyonPadding(child: _SatisInfoBanner(fiyat: note.fiyat));
      }

      if (_talepDurum == 'onaylandi') {
        return _AksiyonPadding(
          child: Column(
            children: [
              _MetinOnayBanner(),
              if (!_degerlendirdiMi) ...[
                const SizedBox(height: 12),
                _DegerlendirButon(
                  yukleniyor: _degerlendirmeYukleniyor,
                  onTap: () => _degerlendirmeDiyalogu(note),
                ),
              ],
              const SizedBox(height: 10),
              _UyusmazlikButon(onTap: () => _uyusmazlikDiyalogu(note)),
            ],
          ),
        );
      }

      if (_talepDurum == 'bekliyor') {
        return _AksiyonPadding(
          child: Column(
            children: [
              _SatisInfoBanner(fiyat: note.fiyat),
              const SizedBox(height: 12),
              _BekleyenTalepBanner(onMesajTap: _saticiIleIletisim),
              const SizedBox(height: 10),
              _UyusmazlikButon(onTap: () => _uyusmazlikDiyalogu(note)),
            ],
          ),
        );
      }

      if (_talepDurum == 'reddedildi') {
        return _AksiyonPadding(
          child: Column(
            children: [
              _SatisInfoBanner(fiyat: note.fiyat),
              const SizedBox(height: 12),
              _RedBanner(onMesajTap: _saticiIleIletisim),
            ],
          ),
        );
      }

      // Henüz talep yok
      return _AksiyonPadding(
        child: Column(
          children: [
            _SatisInfoBanner(fiyat: note.fiyat),
            const SizedBox(height: 12),
            _PrimaryButton(
              label: 'Satın Almak İçin Talep Oluştur',
              icon: Icons.send_rounded,
              renk: const Color(0xFFF59E0B),
              yukleniyor: _islemYapiliyor,
              onTap: _talepOlustur,
            ),
            const SizedBox(height: 10),
            _SaticiMesajButton(onTap: _saticiIleIletisim),
          ],
        ),
      );
    }

    // ── PDF NOTU ────────────────────────────────────────────────────────────────

    // SAHIP (satıcı) görünümü
    if (isOwner) {
      if (note.isFree) {
        return _AksiyonPadding(
          child: _PrimaryButton(
            label: 'PDF\'yi Görüntüle',
            icon: Icons.open_in_new_rounded,
            yukleniyor: _islemYapiliyor,
            onTap: _pdfAc,
          ),
        );
      }
      // Satış notu sahibi → talepleri gör
      return _AksiyonPadding(
        child: Column(
          children: [
            _TalepSayacBanner(sayi: _talepSayisi),
            const SizedBox(height: 12),
            _PrimaryButton(
              label: 'Talepleri Yönet',
              icon: Icons.people_alt_rounded,
              renk: AppColors.primary,
              yukleniyor: false,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => NoteRequestsScreen(note: note),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // ALICI görünümü — ücretsiz not
    if (note.isFree) {
      return _AksiyonPadding(
        child: _PrimaryButton(
          label: 'PDF\'yi Görüntüle ve İndir',
          icon: Icons.download_rounded,
          yukleniyor: _islemYapiliyor,
          onTap: _pdfAc,
        ),
      );
    }

    // ALICI görünümü — satış notu (talep akışı)
    if (_talepDurumStream == null) {
      // Giriş yapmamış kullanıcı
      return _AksiyonPadding(
        child: _SatisInfoBanner(fiyat: note.fiyat),
      );
    }

    return StreamBuilder<String?>(
      stream: _talepDurumStream,
      builder: (context, snap) {
        final durum = snap.data;

        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(color: AppColors.accent),
            ),
          );
        }

        // Onaylandı → PDF erişimi açık
        if (durum == 'onaylandi') {
          return _AksiyonPadding(
            child: Column(
              children: [
                _OnayBanner(),
                const SizedBox(height: 12),
                _PrimaryButton(
                  label: 'Tam PDF\'yi Görüntüle ve İndir',
                  icon: Icons.download_rounded,
                  yukleniyor: _islemYapiliyor,
                  onTap: _pdfAc,
                ),
                if (!_degerlendirdiMi) ...[
                  const SizedBox(height: 10),
                  _DegerlendirButon(
                    yukleniyor: _degerlendirmeYukleniyor,
                    onTap: () => _degerlendirmeDiyalogu(note),
                  ),
                ],
                const SizedBox(height: 10),
                _UyusmazlikButon(onTap: () => _uyusmazlikDiyalogu(note)),
              ],
            ),
          );
        }

        // Bekliyor
        if (durum == 'bekliyor') {
          return _AksiyonPadding(
            child: Column(
              children: [
                _SatisInfoBanner(fiyat: note.fiyat),
                const SizedBox(height: 12),
                _BekleyenTalepBanner(onMesajTap: _saticiIleIletisim),
                const SizedBox(height: 10),
                _UyusmazlikButon(onTap: () => _uyusmazlikDiyalogu(note)),
              ],
            ),
          );
        }

        // Reddedildi
        if (durum == 'reddedildi') {
          return _AksiyonPadding(
            child: Column(
              children: [
                _SatisInfoBanner(fiyat: note.fiyat),
                const SizedBox(height: 12),
                _RedBanner(onMesajTap: _saticiIleIletisim),
              ],
            ),
          );
        }

        // Henüz talep yok → "Talep Oluştur" butonu
        return _AksiyonPadding(
          child: Column(
            children: [
              _SatisInfoBanner(fiyat: note.fiyat),
              const SizedBox(height: 12),
              _PrimaryButton(
                label: 'Talep Oluştur',
                icon: Icons.send_rounded,
                renk: const Color(0xFFF59E0B),
                yukleniyor: _islemYapiliyor,
                onTap: _talepOlustur,
              ),
              const SizedBox(height: 10),
              _SaticiMesajButton(onTap: _saticiIleIletisim),
            ],
          ),
        );
      },
    );
  }

  // ── SliverAppBar ──────────────────────────────────────────────────────────

  static const _gradients = [
    [Color(0xFF6366F1), Color(0xFF8B5CF6)],
    [Color(0xFF0EA5E9), Color(0xFF3B82F6)],
    [Color(0xFF10B981), Color(0xFF059669)],
    [Color(0xFFF59E0B), Color(0xFFEF4444)],
    [Color(0xFF8B5CF6), Color(0xFFEC4899)],
    [Color(0xFF06B6D4), Color(0xFF0EA5E9)],
    [Color(0xFFEF4444), Color(0xFFF97316)],
    [Color(0xFF64748B), Color(0xFF334155)],
    [Color(0xFF7C3AED), Color(0xFF2563EB)],
    [Color(0xFF059669), Color(0xFF0EA5E9)],
  ];

  SliverAppBar _buildSliverAppBar(Note note, bool isOwner) {
    final hash = note.ders.codeUnits.fold(0, (s, c) => s + c);
    final renkler = _gradients[hash % _gradients.length];

    return SliverAppBar(
      expandedHeight: 200,
      pinned: true,
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      actions: [
        IconButton(
          icon: const Icon(Icons.share_rounded),
          onPressed: () {
            final link = '$_kNoteWebBase?noteId=${note.id}';
            final dersStr = note.ders.isNotEmpty ? '\nDers: ${note.ders}' : '';
            final turStr  = note.isFree ? ' (Ücretsiz)' : '';
            Share.share(
              '${note.baslik}$turStr\nErzurum Kampüs uygulamasında paylaşılan not!$dersStr\n\n$link',
              subject: note.baslik,
            );
          },
        ),
        // Linki kopyala
        IconButton(
          icon: const Icon(Icons.link_rounded),
          tooltip: 'Linki Kopyala',
          onPressed: () {
            final link = '$_kNoteWebBase?noteId=${note.id}';
            Clipboard.setData(ClipboardData(text: link));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Not linki kopyalandı!'),
                behavior: SnackBarBehavior.floating,
                duration: Duration(seconds: 2),
              ),
            );
          },
        ),
        if (isOwner) ...[
          IconButton(
            icon: const Icon(Icons.edit_rounded),
            tooltip: 'Düzenle',
            onPressed: () async {
              final guncellendi = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => NoteEditScreen(note: note),
                ),
              );
              if (guncellendi == true && mounted) {
                Navigator.pop(context, true);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: 'Sil',
            onPressed: _notSil,
          ),
        ] else
          IconButton(
            icon: const Icon(Icons.flag_outlined),
            tooltip: 'Şikayet Et',
            onPressed: () => _sikayetDiyalogu(note),
          ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (note.kapakResmiUrl != null)
              CachedNetworkImage(
                imageUrl: note.kapakResmiUrl!,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) =>
                    _GradientBg(renkler: renkler),
                placeholder: (_, __) => _GradientBg(renkler: renkler),
              )
            else
              _GradientBg(renkler: renkler),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withOpacity(0.7),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TurBadge(isFree: note.isFree, fiyat: note.fiyat),
                  const SizedBox(height: 8),
                  Text(
                    note.baslik,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Önizleme Galerisi ─────────────────────────────────────────────────────────

class _PreviewGaleri extends StatefulWidget {
  final List<String> resimler;
  const _PreviewGaleri({required this.resimler});

  @override
  State<_PreviewGaleri> createState() => _PreviewGaleriState();
}

class _PreviewGaleriState extends State<_PreviewGaleri> {
  int _aktif = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Row(
            children: [
              const Icon(Icons.preview_rounded,
                  size: 16, color: AppColors.accent),
              const SizedBox(width: 6),
              const Text(
                'Not Önizlemesi',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${_aktif + 1} / ${widget.resimler.length}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 260,
          child: PageView.builder(
            onPageChanged: (i) => setState(() => _aktif = i),
            itemCount: widget.resimler.length,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: CachedNetworkImage(
                  imageUrl: widget.resimler[i],
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(
                    color: AppColors.surfaceSecondary,
                    child: const Center(
                      child: CircularProgressIndicator(
                          color: AppColors.accent, strokeWidth: 2),
                    ),
                  ),
                  errorWidget: (_, __, ___) => Container(
                    color: AppColors.surfaceSecondary,
                    child: const Icon(Icons.broken_image_rounded,
                        color: AppColors.textMuted),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Nokta indikatörleri
        if (widget.resimler.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              widget.resimler.length,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: _aktif == i ? 20 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: _aktif == i
                      ? AppColors.accent
                      : AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
        // "Tam içeriği görmek için" uyarısı
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.lock_rounded, size: 16, color: AppColors.accent),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Bu, notun önizlemesidir. Tam PDF\'ye erişmek için satıcıya talep gönderin.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.accent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Küçük Widget'lar ──────────────────────────────────────────────────────────

class _AksiyonPadding extends StatelessWidget {
  final Widget child;
  const _AksiyonPadding({required this.child});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child);
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color renk;
  final bool yukleniyor;
  final VoidCallback onTap;
  const _PrimaryButton({
    required this.label,
    required this.icon,
    this.renk = AppColors.accent,
    required this.yukleniyor,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: yukleniyor ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: renk,
          foregroundColor: Colors.white,
          disabledBackgroundColor: renk.withOpacity(0.5),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
          elevation: 0,
        ),
        icon: yukleniyor
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    color: Colors.white, strokeWidth: 2),
              )
            : Icon(icon, size: 20),
        label: Text(label,
            style:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _SatisInfoBanner extends StatelessWidget {
  final double? fiyat;
  const _SatisInfoBanner({this.fiyat});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.sell_rounded,
              size: 20, color: Color(0xFFF59E0B)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              fiyat != null
                  ? 'Bu not ${fiyat!.toStringAsFixed(0)} ₺ karşılığında satışta.\nTalep oluştur, satıcı onaylarsa PDF\'ye erişirsin.'
                  : 'Ücretli not — fiyat için satıcıya sorun.',
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF92400E),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BekleyenTalepBanner extends StatelessWidget {
  final VoidCallback onMesajTap;
  const _BekleyenTalepBanner({required this.onMesajTap});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accent.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_top_rounded,
              size: 20, color: AppColors.accent),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Talebiniz satıcıya iletildi.\nSatıcıyla ödeme için mesajlaşabilirsiniz.',
              style: TextStyle(
                  fontSize: 13, color: AppColors.accent, height: 1.4),
            ),
          ),
          TextButton(
            onPressed: onMesajTap,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accent,
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            child: const Text('Mesaj',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _RedBanner extends StatelessWidget {
  final VoidCallback onMesajTap;
  const _RedBanner({required this.onMesajTap});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.errorSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.error.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cancel_outlined, size: 20, color: AppColors.error),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Talebiniz reddedildi.\nSatıcıyla iletişime geçebilirsiniz.',
              style: TextStyle(
                  fontSize: 13, color: AppColors.error, height: 1.4),
            ),
          ),
          TextButton(
            onPressed: onMesajTap,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Mesaj',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _OnayBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.success.withOpacity(0.3)),
      ),
      child: const Row(
        children: [
          Icon(Icons.check_circle_rounded,
              size: 20, color: AppColors.success),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Talebiniz onaylandı! Tam PDF\'ye erişebilirsiniz.',
              style: TextStyle(
                  fontSize: 13, color: AppColors.success, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetinOnayBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.success.withOpacity(0.3)),
      ),
      child: const Row(
        children: [
          Icon(Icons.check_circle_rounded, size: 22, color: AppColors.success),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Erişim Onaylandı!',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.success,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Tüm fotoğrafların kilidi açıldı. Yukarı kaydırarak görebilirsiniz.',
                  style: TextStyle(fontSize: 12, color: AppColors.success, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TalepSayacBanner extends StatelessWidget {
  final int sayi;
  const _TalepSayacBanner({required this.sayi});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accent.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.people_alt_rounded,
              size: 20, color: AppColors.accent),
          const SizedBox(width: 10),
          Text(
            sayi == 0
                ? 'Henüz talep yok'
                : '$sayi kişi bu notu talep etti',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _SaticiMesajButton extends StatelessWidget {
  final VoidCallback onTap;
  const _SaticiMesajButton({required this.onTap});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textSecondary,
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
        ),
        icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
        label: const Text('Satıcıyla Mesajlaş',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

// ── Genel Kart Widget'ları ────────────────────────────────────────────────────

class _GradientBg extends StatelessWidget {
  final List<Color> renkler;
  const _GradientBg({required this.renkler});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: renkler,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Icon(Icons.description_rounded,
            size: 80, color: Colors.white12),
      );
}

class _TurBadge extends StatelessWidget {
  final bool isFree;
  final double? fiyat;
  const _TurBadge({required this.isFree, this.fiyat});
  @override
  Widget build(BuildContext context) {
    final renk =
        isFree ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
    final ikon =
        isFree ? Icons.volunteer_activism_rounded : Icons.sell_rounded;
    final label = isFree
        ? 'Ücretsiz Bağış'
        : (fiyat != null
            ? '${fiyat!.toStringAsFixed(0)} ₺ Satışta'
            : 'Satışta');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
          color: renk, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final Note note;
  final String? tarih;
  const _InfoCard({required this.note, this.tarih});
  @override
  Widget build(BuildContext context) {
    return _CardWrap(
      child: Column(
        children: [
          _InfoRow(icon: Icons.menu_book_rounded, label: 'Ders', deger: note.ders),
          if (note.universite.isNotEmpty) ...[
            const _Div(),
            _InfoRow(
                icon: Icons.account_balance_rounded,
                label: 'Üniversite',
                deger: note.universite),
          ],
          if (note.bolum.isNotEmpty) ...[
            const _Div(),
            _InfoRow(
                icon: Icons.school_rounded,
                label: 'Bölüm',
                deger: note.bolum),
          ],
          if (note.donem.isNotEmpty) ...[
            const _Div(),
            _InfoRow(
                icon: Icons.calendar_month_rounded,
                label: 'Dönem',
                deger: note.donem),
          ],
          if (tarih != null) ...[
            const _Div(),
            _InfoRow(
                icon: Icons.access_time_rounded,
                label: 'Tarih',
                deger: tarih!),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String deger;
  const _InfoRow({required this.icon, required this.label, required this.deger});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.accent),
            const SizedBox(width: 10),
            Text(label,
                style: const TextStyle(
                    fontSize: 13, color: AppColors.textSecondary)),
            const Spacer(),
            Flexible(
              child: Text(
                deger,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary),
                textAlign: TextAlign.end,
                maxLines: 2,
              ),
            ),
          ],
        ),
      );
}

class _Div extends StatelessWidget {
  const _Div();
  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, color: AppColors.border);
}

class _UploaderCard extends StatelessWidget {
  final Note note;
  final bool isOwner;
  final VoidCallback onMesajTap;
  const _UploaderCard(
      {required this.note,
      required this.isOwner,
      required this.onMesajTap});
  @override
  Widget build(BuildContext context) {
    return _CardWrap(
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: AppColors.accentSoft,
            backgroundImage: note.userPhotoUrl.isNotEmpty
                ? CachedNetworkImageProvider(note.userPhotoUrl)
                : null,
            child: note.userPhotoUrl.isEmpty
                ? const Icon(Icons.person_rounded,
                    size: 26, color: AppColors.accent)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Paylaşan',
                    style: TextStyle(
                        fontSize: 11, color: AppColors.textMuted)),
                Text(note.userAd,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary)),
              ],
            ),
          ),
          if (!isOwner)
            TextButton.icon(
              onPressed: onMesajTap,
              style: TextButton.styleFrom(
                backgroundColor: AppColors.accentSoft,
                foregroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
              label: const Text('Mesaj',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }
}

class _ContentCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  const _ContentCard(
      {required this.title, required this.icon, required this.child});
  @override
  Widget build(BuildContext context) {
    return _CardWrap(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 16, color: AppColors.accent),
            const SizedBox(width: 6),
            Text(title,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary)),
          ]),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  final int indirmeSayisi;
  final int begeniSayisi;
  final int talepSayisi;
  final bool begendim;
  final bool begeniYukleniyor;
  final VoidCallback onBegeni;
  const _StatsCard({
    required this.indirmeSayisi,
    required this.begeniSayisi,
    required this.talepSayisi,
    required this.begendim,
    required this.begeniYukleniyor,
    required this.onBegeni,
  });
  @override
  Widget build(BuildContext context) {
    return _CardWrap(
      child: Row(
        children: [
          const Icon(Icons.download_rounded,
              size: 18, color: AppColors.textMuted),
          const SizedBox(width: 4),
          Text('$indirmeSayisi',
              style: const TextStyle(
                  fontSize: 13, color: AppColors.textSecondary)),
          const SizedBox(width: 14),
          const Icon(Icons.people_alt_outlined,
              size: 18, color: AppColors.textMuted),
          const SizedBox(width: 4),
          Text('$talepSayisi talep',
              style: const TextStyle(
                  fontSize: 13, color: AppColors.textSecondary)),
          const Spacer(),
          if (begeniYukleniyor)
            const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: AppColors.accent))
          else
            GestureDetector(
              onTap: onBegeni,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  begendim
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  key: ValueKey(begendim),
                  color: begendim ? AppColors.error : AppColors.textMuted,
                  size: 22,
                ),
              ),
            ),
          const SizedBox(width: 4),
          Text('$begeniSayisi',
              style: const TextStyle(
                  fontSize: 13, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

class _EtiketChip extends StatelessWidget {
  final String etiket;
  const _EtiketChip({required this.etiket});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
            color: AppColors.accentSoft,
            borderRadius: BorderRadius.circular(20)),
        child: Text('#$etiket',
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.accent)),
      );
}

class _CardWrap extends StatelessWidget {
  final Widget child;
  const _CardWrap({required this.child});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: AppColors.shadowSoft,
                blurRadius: 8,
                offset: const Offset(0, 2))
          ],
        ),
        child: child,
      );
}

// ── Metin Notu Resim Galerisi ─────────────────────────────────────────────────

class _MetinResimGaleri extends StatefulWidget {
  final List<String> resimler;
  final bool isLocked;

  const _MetinResimGaleri({
    required this.resimler,
    this.isLocked = false,
  });

  @override
  State<_MetinResimGaleri> createState() => _MetinResimGaleriState();
}

class _MetinResimGaleriState extends State<_MetinResimGaleri> {
  int _aktifIndex = 0;
  final PageController _pageCtrl = PageController();

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resimler = widget.resimler;
    // Kilitliyse: ilk resim + 1 kilit sayfası; değilse hepsi
    final displayCount = (widget.isLocked && resimler.length > 1) ? 2 : resimler.length;
    final tekResim = displayCount == 1;

    return Column(
      children: [
        SizedBox(
          height: 280,
          child: PageView.builder(
            controller: _pageCtrl,
            itemCount: displayCount,
            onPageChanged: (i) => setState(() => _aktifIndex = i),
            itemBuilder: (_, i) {
              // Kilit sayfası (index 1, kilitliyse)
              if (widget.isLocked && i == 1) {
                return Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF1E1B4B), Color(0xFF312E81)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Üst kilitli görseller stack görünümü
                      SizedBox(
                        height: 70,
                        width: 160,
                        child: Stack(
                          alignment: Alignment.center,
                          children: List.generate(
                            (resimler.length - 1).clamp(1, 3),
                            (idx) => Positioned(
                              left: idx * 18.0,
                              child: Container(
                                width: 56,
                                height: 70,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  color: Colors.white
                                      .withValues(alpha: 0.08 + idx * 0.04),
                                  border: Border.all(
                                      color: Colors.white
                                          .withValues(alpha: 0.2),
                                      width: 1),
                                ),
                                child: const Icon(Icons.image_rounded,
                                    color: Colors.white30, size: 24),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Kilit ikonu
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                              width: 1.5),
                        ),
                        child: const Icon(Icons.lock_rounded,
                            color: Colors.white, size: 22),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${resimler.length - 1} fotoğraf kilitli',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 40),
                        child: Text(
                          'Tüm fotoğrafları görmek için\nsatın al — aşağıdan talep oluştur.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // CTA butonu
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.arrow_downward_rounded,
                                color: Colors.white, size: 15),
                            SizedBox(width: 6),
                            Text(
                              'Satın almak için aşağı kaydır',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }

              // Normal resim sayfası
              return GestureDetector(
                onTap: () => _tamEkranAc(context, i),
                child: CachedNetworkImage(
                  imageUrl: resimler[i],
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(
                    color: AppColors.surfaceSecondary,
                    child: const Center(
                      child: CircularProgressIndicator(
                          color: AppColors.accent, strokeWidth: 2),
                    ),
                  ),
                  errorWidget: (_, __, ___) => Container(
                    color: AppColors.surfaceSecondary,
                    child: const Icon(Icons.broken_image_rounded,
                        color: AppColors.textMuted, size: 48),
                  ),
                ),
              );
            },
          ),
        ),
        // Sayfa noktaları
        if (!tekResim) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              displayCount,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: _aktifIndex == i ? 18 : 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: _aktifIndex == i
                      ? (widget.isLocked && i == 1
                          ? const Color(0xFF8B5CF6)
                          : AppColors.accent)
                      : AppColors.textMuted,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
        // Kilit durumu bilgi banner'ı
        if (widget.isLocked) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF312E81), Color(0xFF4338CA)],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_rounded,
                      size: 18, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Bu içerik satışta',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tüm ${resimler.length} fotoğrafı görmek için aşağıdan satın al.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.8),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _tamEkranAc(BuildContext context, int baslangic) {
    if (widget.isLocked && baslangic > 0) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _TamEkranGaleri(
          resimler: widget.isLocked ? [widget.resimler[0]] : widget.resimler,
          baslangicIndex: baslangic,
        ),
      ),
    );
  }
}

// ── Değerlendir Butonu ────────────────────────────────────────────────────────

class _DegerlendirButon extends StatelessWidget {
  final bool yukleniyor;
  final VoidCallback onTap;
  const _DegerlendirButon({required this.yukleniyor, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: yukleniyor ? null : onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFF59E0B),
          side: const BorderSide(color: Color(0xFFF59E0B)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        icon: yukleniyor
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Color(0xFFF59E0B)),
              )
            : const Icon(Icons.star_rounded, size: 18),
        label: const Text('Bu Notu Değerlendir',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

// ── Uyuşmazlık Butonu ─────────────────────────────────────────────────────────

class _UyusmazlikButon extends StatelessWidget {
  final VoidCallback onTap;
  const _UyusmazlikButon({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.error,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        icon: const Icon(Icons.gavel_rounded, size: 16),
        label: const Text('Sorun Bildir',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

// ── Değerlendirme Listesi ─────────────────────────────────────────────────────

class _DegerlendirmeListesi extends StatelessWidget {
  final String noteId;
  final double ort;
  final int sayi;
  final NoteService service;
  const _DegerlendirmeListesi({
    required this.noteId,
    required this.ort,
    required this.sayi,
    required this.service,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: AppColors.shadowSoft,
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Başlık + ortalama puan
          Row(
            children: [
              const Icon(Icons.star_rounded,
                  size: 16, color: Color(0xFFF59E0B)),
              const SizedBox(width: 6),
              Text(
                'Değerlendirmeler',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star_rounded,
                        size: 14, color: Color(0xFFF59E0B)),
                    const SizedBox(width: 4),
                    Text(
                      '${ort.toStringAsFixed(1)}  ($sayi)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Liste
          StreamBuilder<List<NoteDegerlendirme>>(
            stream: service.degerlendirmelerStream(noteId),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(
                        color: AppColors.accent, strokeWidth: 2),
                  ),
                );
              }
              final liste = snap.data!;
              if (liste.isEmpty) {
                return const Text(
                  'Henüz değerlendirme yok.',
                  style: TextStyle(
                      fontSize: 13, color: AppColors.textMuted),
                );
              }
              return Column(
                children: liste
                    .map((d) => _DegerlendirmeKart(deg: d))
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DegerlendirmeKart extends StatelessWidget {
  final NoteDegerlendirme deg;
  const _DegerlendirmeKart({required this.deg});

  @override
  Widget build(BuildContext context) {
    final tarih = deg.timestamp != null
        ? DateFormat('d MMM y', 'tr_TR').format(deg.timestamp!)
        : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.accentSoft,
            backgroundImage: deg.buyerPhotoUrl.isNotEmpty
                ? CachedNetworkImageProvider(deg.buyerPhotoUrl)
                : null,
            child: deg.buyerPhotoUrl.isEmpty
                ? const Icon(Icons.person_rounded,
                    size: 18, color: AppColors.accent)
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      deg.buyerAd,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary),
                    ),
                    const Spacer(),
                    // Yıldızlar
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(
                        5,
                        (i) => Icon(
                          i < deg.yildiz
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          size: 14,
                          color: const Color(0xFFF59E0B),
                        ),
                      ),
                    ),
                  ],
                ),
                if (tarih.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(tarih,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textMuted)),
                ],
                if (deg.yorum.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    deg.yorum,
                    style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.45),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Tam Ekran Galeri ──────────────────────────────────────────────────────────

class _TamEkranGaleri extends StatelessWidget {
  final List<String> resimler;
  final int baslangicIndex;
  const _TamEkranGaleri(
      {required this.resimler, required this.baslangicIndex});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: PageView.builder(
        controller: PageController(initialPage: baslangicIndex),
        itemCount: resimler.length,
        itemBuilder: (_, i) => InteractiveViewer(
          child: Center(
            child: CachedNetworkImage(
              imageUrl: resimler[i],
              fit: BoxFit.contain,
              placeholder: (_, __) => const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
              errorWidget: (_, __, ___) => const Icon(
                  Icons.broken_image_rounded,
                  color: Colors.white54,
                  size: 64),
            ),
          ),
        ),
      ),
    );
  }
}
