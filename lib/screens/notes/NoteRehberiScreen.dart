import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

class NoteRehberiScreen extends StatelessWidget {
  const NoteRehberiScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          _buildAppBar(context),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bolumBasligi('Not Türleri', Icons.category_rounded),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _TurKarti(
                          ikon: Icons.picture_as_pdf_rounded,
                          renk: AppColors.accent,
                          baslik: 'PDF Notu',
                          aciklama:
                              'Ders notu PDF olarak yüklenir. Kapak resmi isteğe bağlıdır.',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _TurKarti(
                          ikon: Icons.photo_camera_rounded,
                          renk: const Color(0xFF8B5CF6),
                          baslik: 'Fotoğraf Notu',
                          aciklama:
                              'Defterin fotoğrafları yüklenir. PDF gerekmez. Maks 20 fotoğraf.',
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),
                  _bolumBasligi('Paylaşım Türleri', Icons.swap_horiz_rounded),
                  const SizedBox(height: 12),
                  _PaylasimKarsilastirma(),

                  const SizedBox(height: 28),
                  _bolumBasligi(
                      'Alıcı İçin: Nasıl Satın Alınır?', Icons.shopping_bag_rounded),
                  const SizedBox(height: 12),
                  _AdimKarti(
                    adimlar: const [
                      _Adim(
                        ikon: Icons.search_rounded,
                        renk: Color(0xFF6366F1),
                        baslik: 'Notu Bul',
                        aciklama:
                            'Arama yaparak veya listede gezinerek istediğin notu bul. Fiyat ve açıklamayı incele.',
                      ),
                      _Adim(
                        ikon: Icons.photo_library_rounded,
                        renk: Color(0xFF8B5CF6),
                        baslik: 'Önizlemeye Bak',
                        aciklama:
                            'Fotoğraflı notlarda ilk fotoğraf, PDF notlarda satıcının eklediği önizleme görselleri herkese açıktır.',
                      ),
                      _Adim(
                        ikon: Icons.send_rounded,
                        renk: Color(0xFFF59E0B),
                        baslik: 'Talep Oluştur',
                        aciklama:
                            '"Satın Almak İçin Talep Oluştur" butonuna bas. Talebin satıcıya iletilir.',
                      ),
                      _Adim(
                        ikon: Icons.chat_bubble_outline_rounded,
                        renk: Color(0xFF10B981),
                        baslik: 'Satıcıyla Mesajlaş',
                        aciklama:
                            'Uygulama içi sohbet üzerinden satıcıyla iletişime geç. Ödeme yöntemini ve IBAN bilgisini öğren.',
                      ),
                      _Adim(
                        ikon: Icons.payment_rounded,
                        renk: Color(0xFF0EA5E9),
                        baslik: 'Ödemeyi Yap',
                        aciklama:
                            'Satıcıyla anlaştığın yöntemle ödemeyi yap. Havale / EFT / IBAN ile transfer yapabilirsin.',
                      ),
                      _Adim(
                        ikon: Icons.lock_open_rounded,
                        renk: Color(0xFF10B981),
                        baslik: 'Erişim Açılır',
                        aciklama:
                            'Satıcı ödemeyi aldıktan sonra talebi onaylar. Tüm içerik anında açılır: PDF indirebilir, tüm fotoğrafları görebilirsin.',
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),
                  _bolumBasligi(
                      'Satıcı İçin: Nasıl Satılır?', Icons.storefront_rounded),
                  const SizedBox(height: 12),
                  _AdimKarti(
                    renkTema: const Color(0xFF10B981),
                    adimlar: const [
                      _Adim(
                        ikon: Icons.upload_file_rounded,
                        renk: Color(0xFF6366F1),
                        baslik: 'Notu Yükle',
                        aciklama:
                            '"Not Paylaş" butonuna bas. PDF veya fotoğraf türünü seç. Ders, bölüm ve üniversite bilgilerini doldur.',
                      ),
                      _Adim(
                        ikon: Icons.sell_rounded,
                        renk: Color(0xFFF59E0B),
                        baslik: 'Satış Türünü Seç',
                        aciklama:
                            '"Satış" seçeneğini işaretle ve fiyatını belirle. Fotoğraflı notta sadece 1. fotoğraf önizleme olarak görünür, geri kalanlar kilitlidir.',
                      ),
                      _Adim(
                        ikon: Icons.notifications_rounded,
                        renk: Color(0xFF8B5CF6),
                        baslik: 'Talep Bildirim Al',
                        aciklama:
                            'Bir alıcı talep oluşturduğunda bildirim alırsın. "Talepleri Yönet" ekranından takip edebilirsin.',
                      ),
                      _Adim(
                        ikon: Icons.chat_bubble_outline_rounded,
                        renk: Color(0xFF0EA5E9),
                        baslik: 'Alıcıyla Mesajlaş',
                        aciklama:
                            'Alıcıyla uygulama içi sohbet üzerinden konuş. IBAN veya ödeme bilgilerini paylaş.',
                      ),
                      _Adim(
                        ikon: Icons.check_circle_rounded,
                        renk: Color(0xFF10B981),
                        baslik: 'Ödemeyi Al, Onayla',
                        aciklama:
                            'Ödemeyi aldıktan sonra talebi "Onayla" diyerek kapat. Alıcı anında erişim kazanır.',
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),
                  _bolumBasligi(
                      'Güven & Güvenlik', Icons.verified_user_rounded),
                  const SizedBox(height: 12),
                  _GuvenKarti(),

                  const SizedBox(height: 28),
                  _bolumBasligi('İpuçları', Icons.lightbulb_rounded),
                  const SizedBox(height: 12),
                  _IpucuListesi(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  SliverAppBar _buildAppBar(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 200,
      pinned: true,
      backgroundColor: const Color(0xFF312E81),
      foregroundColor: Colors.white,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF312E81), Color(0xFF6366F1), Color(0xFF8B5CF6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              // Arka plan deseni
              Positioned(
                right: -30,
                top: -30,
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Positioned(
                left: -20,
                bottom: -40,
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              // İçerik
              Positioned(
                left: 20,
                right: 20,
                bottom: 28,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.school_rounded,
                          color: Colors.white, size: 26),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Not Paylaşım Rehberi',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Güvenli al, sat ve paylaş.',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bolumBasligi(String baslik, IconData ikon) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: AppColors.accentSoft,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(ikon, size: 16, color: AppColors.accent),
        ),
        const SizedBox(width: 10),
        Text(
          baslik,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

// ── Not Türü Kartı ────────────────────────────────────────────────────────────

class _TurKarti extends StatelessWidget {
  final IconData ikon;
  final Color renk;
  final String baslik;
  final String aciklama;
  const _TurKarti({
    required this.ikon,
    required this.renk,
    required this.baslik,
    required this.aciklama,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: AppColors.shadowSoft,
              blurRadius: 8,
              offset: Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: renk.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(ikon, color: renk, size: 22),
          ),
          const SizedBox(height: 12),
          Text(
            baslik,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            aciklama,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Paylaşım Türü Karşılaştırma ───────────────────────────────────────────────

class _PaylasimKarsilastirma extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: AppColors.shadowSoft,
              blurRadius: 8,
              offset: Offset(0, 2))
        ],
      ),
      child: Column(
        children: [
          // Başlık satırı
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: const BoxDecoration(
              color: AppColors.surfaceSecondary,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                const Expanded(
                  flex: 2,
                  child: SizedBox(),
                ),
                Expanded(
                  flex: 3,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'Ücretsiz',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF59E0B),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'Satış',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Satırlar
          _KarsilastirmaRow(
            ozellik: 'PDF erişimi',
            ucretsiz: 'Herkes indirir',
            satisVal: 'Sadece alıcı',
          ),
          _KarsilastirmaRow(
            ozellik: 'Fotoğraflar',
            ucretsiz: 'Tümü görünür',
            satisVal: '1. fotoğraf açık\ngeri kalanlar kilitli',
          ),
          _KarsilastirmaRow(
            ozellik: 'Talep akışı',
            ucretsizIkon: false,
            satisIkon: true,
            ucretsiz: '—',
            satisVal: 'Talep → Mesajlaş\n→ Ödeme → Onay',
          ),
          _KarsilastirmaRow(
            ozellik: 'Değerlendirme',
            ucretsizIkon: false,
            satisIkon: true,
            ucretsiz: '—',
            satisVal: 'Onay sonrası\nalıcı yorum bırakır',
            sonSatir: true,
          ),
        ],
      ),
    );
  }
}

class _KarsilastirmaRow extends StatelessWidget {
  final String ozellik;
  final String ucretsiz;
  final String satisVal;
  final bool ucretsizIkon;
  final bool satisIkon;
  final bool sonSatir;

  const _KarsilastirmaRow({
    required this.ozellik,
    required this.ucretsiz,
    required this.satisVal,
    this.ucretsizIkon = true,
    this.satisIkon = true,
    this.sonSatir = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        border: sonSatir
            ? null
            : const Border(
                bottom: BorderSide(color: AppColors.border, width: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              ozellik,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (ucretsizIkon)
                  const Icon(Icons.check_circle_rounded,
                      size: 14, color: Color(0xFF10B981)),
                const SizedBox(height: 2),
                Text(
                  ucretsiz,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: ucretsizIkon
                        ? const Color(0xFF10B981)
                        : AppColors.textMuted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (satisIkon)
                  const Icon(Icons.check_circle_rounded,
                      size: 14, color: Color(0xFFF59E0B)),
                const SizedBox(height: 2),
                Text(
                  satisVal,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: satisIkon
                        ? const Color(0xFF92400E)
                        : AppColors.textMuted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Adım Veri Sınıfı ──────────────────────────────────────────────────────────

class _Adim {
  final IconData ikon;
  final Color renk;
  final String baslik;
  final String aciklama;
  const _Adim({
    required this.ikon,
    required this.renk,
    required this.baslik,
    required this.aciklama,
  });
}

// ── Adım Kartı ────────────────────────────────────────────────────────────────

class _AdimKarti extends StatelessWidget {
  final List<_Adim> adimlar;
  final Color renkTema;
  const _AdimKarti({
    required this.adimlar,
    this.renkTema = AppColors.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: AppColors.shadowSoft,
              blurRadius: 8,
              offset: Offset(0, 2))
        ],
      ),
      child: Column(
        children: adimlar.asMap().entries.map((entry) {
          final i = entry.key;
          final adim = entry.value;
          final sonAdim = i == adimlar.length - 1;

          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Sol sütun: numara + çizgi
                SizedBox(
                  width: 56,
                  child: Column(
                    children: [
                      const SizedBox(height: 16),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: adim.renk.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: adim.renk,
                            ),
                          ),
                        ),
                      ),
                      if (!sonAdim) ...[
                        const SizedBox(height: 4),
                        Expanded(
                          child: Container(
                            width: 2,
                            color: AppColors.border,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Sağ sütun: içerik
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        0, 14, 16, sonAdim ? 16 : 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(adim.ikon,
                                size: 16, color: adim.renk),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                adim.baslik,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          adim.aciklama,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ── Güven & Güvenlik Kartı ────────────────────────────────────────────────────

class _GuvenKarti extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Değerlendirme
        _GuvenSatiri(
          ikon: Icons.star_rounded,
          renkArka: const Color(0xFFFFFBEB),
          renkSinir: const Color(0xFFF59E0B),
          renkIkon: const Color(0xFFF59E0B),
          baslik: 'Değerlendirme Sistemi',
          aciklama:
              'Satın aldığın notun kilidini açtıktan sonra 1–5 yıldız ve yorum bırakabilirsin. '
              'Yüksek puanlı satıcıları tercih ederek güvenli alışveriş yapabilirsin.',
        ),
        const SizedBox(height: 10),
        // Uyuşmazlık
        _GuvenSatiri(
          ikon: Icons.gavel_rounded,
          renkArka: const Color(0xFFFEF2F2),
          renkSinir: AppColors.error,
          renkIkon: AppColors.error,
          baslik: 'Uyuşmazlık Bildirimi',
          aciklama:
              '"Sorun Bildir" butonu ile uyuşmazlığı uygulama ekibine iletebilirsin. '
              'Bildirilen satıcılar incelenir; 3 veya daha fazla uyuşmazlık alan satıcılar uyarılır veya askıya alınır.',
        ),
        const SizedBox(height: 10),
        // Chat kaydı
        _GuvenSatiri(
          ikon: Icons.forum_rounded,
          renkArka: AppColors.accentSoft,
          renkSinir: AppColors.accent,
          renkIkon: AppColors.accent,
          baslik: 'Sohbet Kaydı',
          aciklama:
              'Alıcı–satıcı mesajlaşması uygulama içinde gerçekleşir ve kayıt altındadır. '
              'Anlaşmazlıklarda konuşma geçmişi kanıt olarak kullanılabilir.',
        ),
      ],
    );
  }
}

class _GuvenSatiri extends StatelessWidget {
  final IconData ikon;
  final Color renkArka;
  final Color renkSinir;
  final Color renkIkon;
  final String baslik;
  final String aciklama;

  const _GuvenSatiri({
    required this.ikon,
    required this.renkArka,
    required this.renkSinir,
    required this.renkIkon,
    required this.baslik,
    required this.aciklama,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: renkArka,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: renkSinir.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: renkIkon.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(ikon, color: renkIkon, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  baslik,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: renkIkon,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  aciklama,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: renkIkon.withValues(alpha: 0.75),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── İpucu Listesi ─────────────────────────────────────────────────────────────

class _IpucuListesi extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const ipuclari = [
      (
        ikon: Icons.preview_rounded,
        metin:
            'Satın almadan önce önizleme fotoğraflarını dikkatlice incele. Notun gerçekten işe yarayacağından emin ol.'
      ),
      (
        ikon: Icons.chat_rounded,
        metin:
            'Tüm ödeme ve anlaşmaları uygulama içi sohbet üzerinden yap. Uygulama dışına çıkmaya seni zorlayan satıcılara dikkat et.'
      ),
      (
        ikon: Icons.star_rounded,
        metin:
            'Önceki alıcıların yıldız ve yorumlarına bak. Puanı yüksek satıcılar daha güvenilirdir.'
      ),
      (
        ikon: Icons.warning_amber_rounded,
        metin:
            'Tanımadığın birine önceden büyük meblağ göndermekten kaçın. Önce notu talep et, sonra ödemeyi yap.'
      ),
      (
        ikon: Icons.gavel_rounded,
        metin:
            'Sorun yaşarsan bekleme — hemen "Sorun Bildir" butonunu kullan. Ekibimiz 24 saat içinde inceleme yapar.'
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: AppColors.shadowSoft,
              blurRadius: 8,
              offset: Offset(0, 2))
        ],
      ),
      child: Column(
        children: ipuclari.asMap().entries.map((e) {
          final sonMu = e.key == ipuclari.length - 1;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              border: sonMu
                  ? null
                  : const Border(
                      bottom:
                          BorderSide(color: AppColors.border, width: 0.5)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(e.value.ikon,
                      size: 16, color: AppColors.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    e.value.metin,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}
