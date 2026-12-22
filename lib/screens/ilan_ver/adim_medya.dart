part of '../NewPostScreenState.dart';

// 1. adım: fotoğraf / video, ilan türü, eşya durumu, kayıp eşyada sahibin adı.

class _AdimMedya extends StatelessWidget {
  const _AdimMedya({required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    const fotografIpucuAnahtari = 'ipucu_ilan_fotograf';
    final fotografIpucu =
        s._medya.isEmpty &&
        !s._isEdit &&
        KapatilanIpuclari.durum(fotografIpucuAnahtari) != true;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MedyaSahnesi(key: s._medyaKey, state: s),
          if (fotografIpucu) ...[
            const SizedBox(height: 12),
            KampusIpucu(
              hatirlaAnahtari: fotografIpucuAnahtari,
              ikon: Icons.photo_camera_rounded,
              yogun: true,
              baslik: 'Net bir fotoğraf her şeyi değiştirir',
              mesaj:
                  'Aydınlık bir yerde, eşyanın tamamı görünecek şekilde çek. '
                  'İlk fotoğraf ilanının vitrini olur.',
              onKapat: () => s._guncelle(() {}),
            ),
          ],
          const SizedBox(height: 24),
          Text(
            'İlan türü',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: context.rBaslik,
            ),
          ),
          const SizedBox(height: 14),
          if (s._isEdit) ...[
            const KampusIpucu(
              ton: KampusTon.bilgi,
              ikon: Icons.lock_outline_rounded,
              yogun: true,
              baslik: 'İlan türü sabit kalır',
              mesaj:
                  'Fotoğrafları, kategoriyi ve tüm detayları '
                  'güncelleyebilirsin.',
            ),
            const SizedBox(height: 12),
          ],
          for (final tur in _ilanTurleri) _TurKarti(tur: tur, state: s),
          if (s._kayip) ...[
            const SizedBox(height: 10),
            _KayipTuruBolumu(key: s._kayipTuruKey, state: s),
          ],
          if (s._sahipBolumuGorunur) ...[
            const SizedBox(height: 14),
            _SahipBolumu(key: s._sahipKey, state: s),
          ],
          if (s._kayip && s._kayipTuru == KayipTuru.kaybettim) ...[
            const SizedBox(height: 14),
            const KampusIpucu(
              key: ValueKey('ipucu_kaybettim'),
              ikon: Icons.favorite_rounded,
              baslik: 'Geçmiş olsun',
              mesaj:
                  'Eşyanın fotoğrafı yoksa benzer bir fotoğraf ekleyebilirsin. '
                  'Detaylı açıklama, bulan kişinin seni hemen tanımasını '
                  'sağlar.',
            ),
          ],
          if (s._postType == PostTypeEnum.ikinciEl) ...[
            const SizedBox(height: 10),
            _Bolum(
              baslik: 'Eşya durumu',
              ek: 'opsiyonel',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final d in EsyaDurumu.values)
                    _Secenek(
                      etiket: d.deger,
                      ikon: d.ikon,
                      ikonRengi: d.renk,
                      secili: s._condition == d.deger,
                      onTap: () => s._formuGuncelle(
                        () => s._condition = s._condition == d.deger
                            ? ''
                            : d.deger,
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (s._postType == PostTypeEnum.bagis) ...[
            const SizedBox(height: 10),
            const KampusIpucu(
              key: ValueKey('ipucu_bagis'),
              ton: KampusTon.basari,
              ikon: Icons.volunteer_activism_rounded,
              baslik: 'Ne güzel bir iyilik',
              mesaj:
                  'Bağış ilanları ücretsizdir. Eşyan, ihtiyacı olan bir '
                  'öğrenciye ulaşacak.',
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Medya sahnesi
// ─────────────────────────────────────────────────────────────────────────────

class _MedyaSahnesi extends StatefulWidget {
  const _MedyaSahnesi({super.key, required this.state});
  final _NewPostScreenState state;

  @override
  State<_MedyaSahnesi> createState() => _MedyaSahnesiState();
}

// Sayfa göstergesi kendi state'ini yönetir; üst widget gereksiz yere çizilmez.
class _MedyaSahnesiState extends State<_MedyaSahnesi> {
  int _sayfa = 0;

  @override
  void initState() {
    super.initState();
    widget.state._mediaPager.addListener(_sayfaDegisti);
    // Adımlar arasında dönüldüğünde sayfa geri yüklenmiş olabilir.
    WidgetsBinding.instance.addPostFrameCallback((_) => _sayfaDegisti());
  }

  @override
  void dispose() {
    widget.state._mediaPager.removeListener(_sayfaDegisti);
    super.dispose();
  }

  void _sayfaDegisti() {
    final pager = widget.state._mediaPager;
    if (!mounted || !pager.hasClients) return;
    final sayfa = pager.page?.round() ?? 0;
    if (sayfa != _sayfa) setState(() => _sayfa = sayfa);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final medya = s._medya;
    final adet = medya.length;
    final aktif = adet == 0 ? 0 : _sayfa.clamp(0, adet - 1);
    final kapak = medya.indexWhere((m) => m.resim);
    final degisebilir = !s._isSubmitting;

    return RepaintBoundary(
      child: Container(
        // Yazı büyütüldüğünde boş sahnedeki iki satır da sığsın.
        height: 190 + MediaQuery.textScalerOf(context).scale(50),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1B4B), // fotoğraf çözülene kadar
          borderRadius: BorderRadius.circular(24),
          boxShadow: context.isDark
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x261E1B4B),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (adet == 0)
                _BosSahne(onTap: s._showMediaPicker)
              else
                PageView.builder(
                  controller: s._mediaPager,
                  itemCount: adet,
                  itemBuilder: (_, i) {
                    final oge = medya[i];
                    final gizleme = s._gizlemeGorunumu(oge);
                    return _MedyaSayfasi(
                      oge: oge,
                      kapak: adet > 1 && i == kapak,
                      degisebilir: degisebilir,
                      onSil: () => s._medyaSil(i),
                      onKapakYap: oge.resim && i != kapak
                          ? () => s._kapakYap(i)
                          : null,
                      onBuyut: () => s._medyayiBuyut(oge, gizleme.yol),
                      gizliYol: gizleme.yol,
                      gizlemeRozeti: gizleme.rozet,
                    );
                  },
                ),
              if (s._ocrCalisiyor) const _TaramaKatmani(),
              if (adet > 0)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 10, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: adet > 1
                              ? IgnorePointer(
                                  child: _SayfaNoktalari(
                                    adet: adet,
                                    aktif: aktif,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        if (s._dahaEklenebilir && degisebilir)
                          _SahneDugmesi(
                            ikon: Icons.add_rounded,
                            etiket: 'Daha Ekle',
                            onTap: s._showMediaPicker,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SayfaNoktalari extends StatelessWidget {
  const _SayfaNoktalari({required this.adet, required this.aktif});
  final int adet;
  final int aktif;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${aktif + 1} / $adet',
    child: Row(
      children: [
        for (var i = 0; i < adet; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.only(right: 5),
            width: i == aktif ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == aktif ? Colors.white : Colors.white54,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    ),
  );
}

/// Fotoğrafın üstünde duran küçük düğme (dokunma alanı 44 px).
class _SahneDugmesi extends StatelessWidget {
  const _SahneDugmesi({
    required this.ikon,
    required this.etiket,
    required this.onTap,
  });

  final IconData ikon;
  final String etiket;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: etiket,
    excludeSemantics: true,
    child: _Basilabilir(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: _SahneRozeti(ikon: ikon, metin: etiket, buyuk: true),
      ),
    ),
  );
}

/// Fotoğraf üstünde yarı saydam koyu rozet. (Buzlu cam yerine düz renk:
/// kaydırırken her karede bulanıklık hesaplanmaz.)
class _SahneRozeti extends StatelessWidget {
  const _SahneRozeti({
    required this.metin,
    this.ikon,
    this.ikonRengi = Colors.white,
    this.yukleniyor = false,
    this.buyuk = false,
  });

  final String metin;
  final IconData? ikon;
  final Color ikonRengi;
  final bool yukleniyor;
  final bool buyuk;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: buyuk ? 36 : 26),
    padding: EdgeInsets.symmetric(horizontal: buyuk ? 13 : 10, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0xA6111022),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (yukleniyor)
          const SizedBox.square(
            dimension: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: Color(0xFFC4B5FD),
            ),
          )
        else if (ikon != null)
          Icon(ikon, size: buyuk ? 18 : 14, color: ikonRengi),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            metin,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: buyuk ? 13 : 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

class _MedyaSayfasi extends StatelessWidget {
  const _MedyaSayfasi({
    required this.oge,
    required this.kapak,
    required this.degisebilir,
    required this.onSil,
    required this.onBuyut,
    this.onKapakYap,
    this.gizliYol,
    this.gizlemeRozeti,
  });

  final _MedyaOgesi oge;
  final bool kapak;
  final bool degisebilir;
  final VoidCallback onSil;
  final VoidCallback onBuyut;

  /// null: bu öge zaten kapak ya da kapak olamaz (video).
  final VoidCallback? onKapakYap;

  /// Kişisel bilgileri gizlenmiş hâli (ilanda bu görünecek).
  final String? gizliYol;
  final _GizlemeRozeti? gizlemeRozeti;

  static const _kalkan = Color(0xFF6EE7B7);

  Widget? _rozet() => switch (gizlemeRozeti) {
    _GizlemeRozeti.gizleniyor => const _SahneRozeti(
      metin: 'Bilgiler gizleniyor…',
      yukleniyor: true,
    ),
    _GizlemeRozeti.gizlendi => const _SahneRozeti(
      ikon: Icons.shield_rounded,
      ikonRengi: _kalkan,
      metin: 'Bilgiler gizlendi',
    ),
    _GizlemeRozeti.kisiselGizlendi => const _SahneRozeti(
      ikon: Icons.shield_rounded,
      ikonRengi: _kalkan,
      metin: 'Kişisel bilgi gizlendi',
    ),
    _GizlemeRozeti.gizlenemedi => const _SahneRozeti(
      ikon: Icons.error_outline_rounded,
      ikonRengi: Color(0xFFFCA5A5),
      metin: 'Gizlenemedi',
    ),
    null => null,
  };

  static Widget _bozuk() => const ColoredBox(
    color: Color(0xFF1E1B4B),
    child: Center(
      child: Icon(Icons.broken_image_outlined, color: Colors.white38, size: 36),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final yol = gizliYol ?? oge.onizlemeYolu;
    final rozet = _rozet();
    final Widget gorsel;
    if (yol == null) {
      gorsel = const ColoredBox(color: Color(0xFF1E1B4B));
    } else if (gizliYol == null && oge.onizlemeAgdan) {
      gorsel = CachedNetworkImage(
        imageUrl: yol,
        memCacheWidth: 900,
        fit: BoxFit.cover,
        placeholder: (_, _) => const ColoredBox(
          color: Color(0xFF1E1B4B),
          child: Center(
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white54,
            ),
          ),
        ),
        errorWidget: (_, _, _) => _bozuk(),
      );
    } else {
      gorsel = Image.file(
        File(yol),
        fit: BoxFit.cover,
        cacheWidth: 900,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _bozuk(),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          button: true,
          label: oge.resim ? 'Fotoğrafı büyüt' : 'Videoyu oynat',
          child: GestureDetector(
            onTap: onBuyut,
            child: Stack(
              fit: StackFit.expand,
              children: [
                gorsel,
                if (oge.video)
                  const ColoredBox(
                    color: Colors.black26,
                    child: Center(
                      child: Icon(
                        Icons.play_circle_fill_rounded,
                        color: Colors.white,
                        size: 60,
                      ),
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0x99000000)],
                      stops: [0.55, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 60,
          child: IgnorePointer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kapak)
                  const _SahneRozeti(
                    ikon: Icons.star_rounded,
                    ikonRengi: Color(0xFFFBBF24),
                    metin: 'Kapak',
                  ),
                if (kapak && rozet != null) const SizedBox(height: 6),
                ?rozet,
              ],
            ),
          ),
        ),
        if (degisebilir && onKapakYap != null)
          Positioned(
            top: rozet == null ? 6 : 40,
            left: 8,
            child: _SahneDugmesi(
              ikon: Icons.star_border_rounded,
              etiket: 'Kapak Yap',
              onTap: onKapakYap!,
            ),
          ),
        if (degisebilir)
          Positioned(
            top: 4,
            right: 4,
            child: Semantics(
              button: true,
              label: oge.resim ? 'Fotoğrafı kaldır' : 'Videoyu kaldır',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onSil,
                child: Container(
                  width: 36,
                  height: 36,
                  margin: const EdgeInsets.all(6), // 48 px dokunma alanı
                  decoration: const BoxDecoration(
                    color: Color(0xA6111022),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fotoğrafı tam ekranda, kırpılmadan gösterir.
Future<void> _fotografiBuyut(
  BuildContext context, {
  File? dosya,
  String? url,
  bool gizlendi = false,
}) {
  HapticFeedback.selectionClick();
  return showDialog<void>(
    context: context,
    useSafeArea: false,
    barrierColor: const Color(0xF20B0A18),
    builder: (ctx) {
      final kenar = MediaQuery.viewPaddingOf(ctx);
      return Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              maxScale: 4,
              child: dosya != null
                  ? Image.file(
                      dosya,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox(),
                    )
                  : CachedNetworkImage(
                      imageUrl: url ?? '',
                      fit: BoxFit.contain,
                      errorWidget: (_, _, _) => const SizedBox(),
                    ),
            ),
          ),
          Positioned(
            top: kenar.top + 6,
            right: 8,
            child: IconButton(
              tooltip: 'Kapat',
              onPressed: () => Navigator.pop(ctx),
              constraints: const BoxConstraints.tightFor(width: 46, height: 46),
              style: IconButton.styleFrom(backgroundColor: Colors.black38),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ),
          if (gizlendi)
            Positioned(
              left: 20,
              right: 20,
              bottom: kenar.bottom + 24,
              child: const IgnorePointer(
                child: Center(
                  child: Material(
                    type: MaterialType.transparency,
                    child: _SahneRozeti(
                      ikon: Icons.shield_rounded,
                      ikonRengi: Color(0xFF6EE7B7),
                      metin: 'İlanda böyle görünecek',
                      buyuk: true,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// İsim aranırken fotoğrafın üstünde: hafif bir tarama çizgisi + rozet.
/// Dokunmaları engellemez; kısa taramalarda (<250 ms) hiç görünmez.
class _TaramaKatmani extends StatelessWidget {
  const _TaramaKatmani();

  @override
  Widget build(BuildContext context) {
    final azHareket = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return IgnorePointer(
      child: _GecikmeliGoster(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (!azHareket) const _TaramaCizgisi(),
            const Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: EdgeInsets.only(left: 12, bottom: 30),
                child: _SahneRozeti(metin: 'İsim aranıyor…', yukleniyor: true),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaramaCizgisi extends StatefulWidget {
  const _TaramaCizgisi();

  @override
  State<_TaramaCizgisi> createState() => _TaramaCizgisiState();
}

class _TaramaCizgisiState extends State<_TaramaCizgisi>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kontrol = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);
  late final CurvedAnimation _egriAnim = CurvedAnimation(
    parent: _kontrol,
    curve: Curves.easeInOutCubic,
  );

  static const _bant = 26.0;

  @override
  void dispose() {
    _egriAnim.dispose();
    _kontrol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, kisit) => AnimatedBuilder(
        animation: _egriAnim,
        builder: (_, cocuk) => Transform.translate(
          offset: Offset(0, _egriAnim.value * (kisit.maxHeight - _bant)),
          child: cocuk,
        ),
        child: const Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: _bant,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00A78BFA),
                    Color(0x40A78BFA),
                    Color(0xCCDDD6FE),
                    Color(0x40A78BFA),
                    Color(0x00A78BFA),
                  ],
                  stops: [0, 0.42, 0.5, 0.58, 1],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BosSahne extends StatelessWidget {
  const _BosSahne({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Fotoğraf veya video ekle',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1E1B4B), Color(0xFF4C1D95), Color(0xFF1E1B4B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24, width: 1.5),
                ),
                child: const Icon(
                  Icons.add_photo_alternate_outlined,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Fotoğraf veya Video Ekle',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Galeriden seç ya da fotoğraf çek',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFC7D2FE), fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  İlan türü
// ─────────────────────────────────────────────────────────────────────────────

class _TurKarti extends StatelessWidget {
  const _TurKarti({required this.tur, required this.state});
  final _IlanTuru tur;
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final secili = state._postType == tur.tur;
    final kilitli = state._isEdit && !secili;
    final renk = tur.gecis.first;
    return AnimatedOpacity(
      opacity: kilitli ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: Semantics(
        button: true,
        selected: secili,
        child: _Basilabilir(
          olcek: 0.99,
          onTap: () => state._turSec(tur.tur),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: secili ? tur.gecis : [context.rKart, context.rKart],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: secili ? Colors.transparent : context.rCizgi,
                width: 1.5,
              ),
              boxShadow: secili && !context.isDark
                  ? [
                      BoxShadow(
                        color: renk.withValues(alpha: 0.32),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: secili
                        ? Colors.white.withValues(alpha: 0.2)
                        : context.rIkonZemini(renk),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    tur.ikon,
                    size: 22,
                    color: secili ? Colors.white : context.rIkon(renk),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tur.ad,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: secili ? Colors.white : context.rBaslik,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        tur.alt,
                        style: TextStyle(
                          fontSize: 13,
                          color: secili
                              ? Colors.white.withValues(alpha: 0.9)
                              : context.rAlt,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (kilitli)
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 18,
                    color: context.rSilik,
                  )
                else
                  _SecimDairesi(secili: secili, renk: renk),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SecimDairesi extends StatelessWidget {
  const _SecimDairesi({required this.secili, required this.renk});
  final bool secili;
  final Color renk;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: secili ? Colors.white : Colors.transparent,
      border: Border.all(
        color: secili ? Colors.transparent : context.rSilik,
        width: secili ? 0 : 1.6,
      ),
    ),
    child: secili ? Icon(Icons.check_rounded, size: 15, color: renk) : null,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Kayıp eşya: buldum / kaybettim
// ─────────────────────────────────────────────────────────────────────────────

class _KayipTuruBolumu extends StatelessWidget {
  const _KayipTuruBolumu({super.key, required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    Widget kart(String deger, String baslik, String alt, IconData ikon) =>
        Expanded(
          child: _KayipTuruKarti(
            baslik: baslik,
            alt: alt,
            ikon: ikon,
            secili: s._kayipTuru == deger,
            kilitli: s._kayipTuruKilitli,
            hata: s._kayipTuruHata,
            onTap: () => s._kayipTuruSec(deger),
          ),
        );
    return _Bolum(
      baslik: 'Ne oldu?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                kart(
                  KayipTuru.buldum,
                  'Buldum',
                  'Sahibini arıyorum',
                  Icons.inventory_2_rounded,
                ),
                const SizedBox(width: 10),
                kart(
                  KayipTuru.kaybettim,
                  'Kaybettim',
                  'Eşyamı arıyorum',
                  Icons.manage_search_rounded,
                ),
              ],
            ),
          ),
          _AlanHatasi(
            s._kayipTuruHata
                ? 'Birini seçer misin? Böylece ilanını doğru kişilere '
                      'ulaştırırız.'
                : null,
          ),
        ],
      ),
    );
  }
}

class _KayipTuruKarti extends StatelessWidget {
  const _KayipTuruKarti({
    required this.baslik,
    required this.alt,
    required this.ikon,
    required this.secili,
    required this.kilitli,
    required this.hata,
    required this.onTap,
  });

  final String baslik;
  final String alt;
  final IconData ikon;
  final bool secili;
  final bool kilitli;
  final bool hata;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final renk = _kayipGecisi.first;
    return AnimatedOpacity(
      opacity: kilitli && !secili ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: Semantics(
        button: true,
        selected: secili,
        label: '$baslik: $alt',
        excludeSemantics: true,
        child: _Basilabilir(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: secili ? _kayipGecisi : [context.rAlan, context.rAlan],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: secili
                    ? Colors.transparent
                    : hata
                    ? context.kcHata
                    : context.rCizgi,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: secili
                            ? Colors.white.withValues(alpha: 0.2)
                            : context.rIkonZemini(renk),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        ikon,
                        size: 19,
                        color: secili
                            ? Colors.white
                            : context.rIkon(const Color(0xFFD97706)),
                      ),
                    ),
                    const Spacer(),
                    if (kilitli && !secili)
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: context.rSilik,
                      )
                    else
                      _SecimDairesi(secili: secili, renk: renk),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  baslik,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: secili ? Colors.white : context.rBaslik,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  alt,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: secili ? Colors.white : context.rAlt,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Eşya sahibi — üstte duruma göre değişen bilgi kartı, altta isim alanı
// ─────────────────────────────────────────────────────────────────────────────

class _SahipBolumu extends StatelessWidget {
  const _SahipBolumu({super.key, required this.state});
  final _NewPostScreenState state;

  static final _isimKarakterleri = FilteringTextInputFormatter.allow(
    RegExp(r"[A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû' \-]"),
  );

  @override
  Widget build(BuildContext context) {
    return _Bolum(
      baslik: 'Eşyanın sahibi',
      ek: 'opsiyonel',
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: state._sahipCtrl,
        builder: (_, deger, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: _egri,
              alignment: Alignment.topCenter,
              child: _ipucu(Turkce.sadelestir(deger.text)),
            ),
            const SizedBox(height: 12),
            _Alan(
              ctrl: state._sahipCtrl,
              ipucu: 'Ad Soyad',
              ikon: Icons.person_search_outlined,
              harf: TextCapitalization.words,
              suzgecler: [
                _isimKarakterleri,
                LengthLimitingTextInputFormatter(IlanKurallari.sahipAdiEnFazla),
              ],
              vurgu: const Color(0xFFF59E0B),
              hata: state._sahipHata,
              sonraki: TextInputAction.done,
            ),
          ],
        ),
      ),
    );
  }

  Widget _ipucu(String ad) {
    final s = state;

    if (s._ocrCalisiyor && (ad.isEmpty || ad == s._otomatikAd)) {
      return const KampusIpucu(
        key: ValueKey('ocr_taraniyor'),
        ton: KampusTon.sihir,
        yukleniyor: true,
        baslik: 'Fotoğraftaki yazılara bakıyoruz…',
        mesaj:
            'Birkaç saniye sürebilir. Beklemene gerek yok, bu arada devam '
            'edebilirsin.',
      );
    }

    if (ad.isNotEmpty && ad == s._otomatikAd) {
      return KampusIpucu(
        key: const ValueKey('ocr_otomatik'),
        ton: KampusTon.basari,
        ikon: Icons.auto_awesome_rounded,
        baslik: 'İsmi fotoğraftan okuduk',
        mesaj:
            '"$ad" doğruysa dokunmana gerek yok, değilse aşağıdan '
            'düzeltebilirsin. İlan yayınlanınca bu isimdeki kullanıcıya haber '
            'vereceğiz.',
        aksiyonlar: [
          KampusIpucuAksiyonu(
            etiket: 'Geri Al',
            ikon: Icons.undo_rounded,
            onTap: s._otomatikAdiGeriAl,
          ),
        ],
      );
    }

    if (ad.isNotEmpty) {
      if (!Turkce.aramaAnahtari(ad).contains(' ')) {
        return const KampusIpucu(
          key: ValueKey('ocr_tek_kelime'),
          ikon: Icons.person_add_alt_1_rounded,
          baslik: 'Soyadını da ekler misin?',
          mesaj:
              'Ad ve soyad birlikte olursa eşleşen kullanıcıya otomatik haber '
              'verebiliriz.',
        );
      }
      return KampusIpucu(
        key: const ValueKey('ocr_yazildi'),
        ton: KampusTon.bilgi,
        ikon: Icons.notifications_active_rounded,
        baslik: 'Harika, sahibine haber vereceğiz',
        mesaj:
            'İlan yayınlanınca "$ad" ismiyle eşleşen kullanıcıya bildirim '
            'göndereceğiz.',
      );
    }

    // ── Alan boş ──
    final sonuc = s._ocrSonucu;
    final adaylar = sonuc?.adaylar ?? const <IsimAdayi>[];
    if (adaylar.isNotEmpty) {
      return KampusIpucu(
        key: const ValueKey('ocr_oneriler'),
        ton: KampusTon.sihir,
        ikon: Icons.person_search_rounded,
        baslik: adaylar.length == 1
            ? 'Bu isim olabilir mi?'
            : 'Bu isimlerden biri olabilir mi?',
        mesaj:
            'Fotoğrafta gördük. Doğruysa dokunman yeterli; değilse kendin '
            'yazabilir ya da boş bırakabilirsin.',
        aksiyonlar: [
          for (final a in adaylar.take(3))
            KampusIpucuAksiyonu(
              etiket: a.isim,
              ikon: Icons.person_rounded,
              vurgulu: a.kesin,
              onTap: () => s._adayiSec(a),
            ),
        ],
      );
    }

    switch (sonuc?.durum) {
      case OcrDurumu.yaziYok:
        return const KampusIpucu(
          key: ValueKey('ocr_yazi_yok'),
          ikon: Icons.text_fields_rounded,
          baslik: 'Fotoğrafta yazı bulamadık',
          mesaj:
              'Eşyanın üzerinde bir isim varsa aşağıya kendin yazabilirsin. '
              'İsim yoksa bu alanı boş bırakman sorun değil.',
        );
      case OcrDurumu.isimYok:
        return const KampusIpucu(
          key: ValueKey('ocr_isim_yok'),
          ikon: Icons.manage_search_rounded,
          baslik: 'Yazı var ama isim bulamadık',
          mesaj:
              'Üzerinde bir isim görüyorsan aşağıya yazabilirsin. Yoksa boş '
              'bırakabilirsin, hiç sorun değil.',
        );
      case OcrDurumu.okunamadi:
        return KampusIpucu(
          key: const ValueKey('ocr_okunamadi'),
          ton: KampusTon.uyari,
          ikon: Icons.image_search_rounded,
          baslik: 'Fotoğrafı okuyamadık',
          mesaj:
              'Tekrar deneyebilir ya da ismi kendin yazabilirsin. İsim yoksa '
              'boş bırakabilirsin.',
          aksiyonlar: [
            KampusIpucuAksiyonu(
              etiket: 'Tekrar Dene',
              ikon: Icons.refresh_rounded,
              vurgulu: true,
              onTap: () => s._ocrBaslat(hepsi: true),
            ),
          ],
        );
      default:
        final taranabilir = s._ocrUygun && s._yeniResimDosyalari.isNotEmpty;
        return KampusIpucu(
          key: const ValueKey('ocr_bekliyor'),
          ton: KampusTon.bilgi,
          ikon: Icons.badge_outlined,
          baslik: 'Eşyanın üzerinde isim var mı?',
          mesaj: taranabilir
              ? 'Fotoğraftaki ismi okumayı deneyebiliriz. İstersen kendin de '
                    'yazabilirsin; isim yoksa boş bırakabilirsin.'
              : s._ocrUygun
              ? 'Fotoğraf eklediğinde üzerindeki ismi okumayı deneriz. '
                    'Bulamazsak kendin yazabilir ya da boş bırakabilirsin.'
              : 'Ad ve soyad yazarsan eşleşen kullanıcıya haber verebiliriz. '
                    'İsim yoksa boş bırakman sorun değil.',
          aksiyonlar: [
            if (taranabilir)
              KampusIpucuAksiyonu(
                etiket: 'Fotoğrafı Tara',
                ikon: Icons.document_scanner_rounded,
                vurgulu: true,
                onTap: () => s._ocrBaslat(hepsi: true),
              ),
          ],
        );
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Fotoğraf / video / kamera seçimi
// ─────────────────────────────────────────────────────────────────────────────

enum _MedyaKaynagi { galeri, kamera, video }

class _MedyaSecimSayfasi extends StatelessWidget {
  const _MedyaSecimSayfasi({
    required this.resimKalan,
    required this.videoKalan,
    required this.kartIlani,
  });

  final int resimKalan;
  final int videoKalan;

  /// Kimlik / banka kartı ilanı: videodaki bilgiler gizlenemediği için kapalı.
  final bool kartIlani;

  @override
  Widget build(BuildContext context) {
    final resimAcik = resimKalan > 0;
    final videoAcik = videoKalan > 0 && !kartIlani;
    return Container(
      margin: const EdgeInsets.only(top: 24),
      decoration: BoxDecoration(
        color: context.rKart,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          12,
          24,
          MediaQuery.paddingOf(context).bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.rCizgi,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Ne eklemek istersin?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: context.rBaslik,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _buyukSecenek(
                    context,
                    ikon: Icons.photo_library_rounded,
                    etiket: 'Fotoğraf',
                    alt: resimAcik ? 'Galeriden seç' : 'Sınır doldu',
                    acik: resimAcik,
                    gecis: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    kaynak: _MedyaKaynagi.galeri,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buyukSecenek(
                    context,
                    ikon: Icons.video_library_rounded,
                    etiket: 'Video',
                    alt: kartIlani
                        ? 'Kartlarda kapalı'
                        : videoAcik
                        ? 'Galeriden seç'
                        : 'Sınır doldu',
                    acik: videoAcik,
                    gecis: const [Color(0xFF059669), Color(0xFF0284C7)],
                    kaynak: _MedyaKaynagi.video,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Opacity(
              opacity: resimAcik ? 1 : 0.45,
              child: Semantics(
                button: true,
                child: _Basilabilir(
                  onTap: () => Navigator.pop(context, _MedyaKaynagi.kamera),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 54),
                    decoration: BoxDecoration(
                      color: context.rAlan,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.rCizgi, width: 1.5),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.photo_camera_rounded,
                          size: 20,
                          color: context.kcVurgu,
                        ),
                        const SizedBox(width: 9),
                        Text(
                          'Kamerayla Çek',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: context.rBaslik,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'En fazla ${IlanKurallari.enFazlaFotograf} fotoğraf ve '
              '${IlanKurallari.enFazlaVideo} video '
              '(${IlanKurallari.enBuyukVideoMb} MB) ekleyebilirsin.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: context.rAlt,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buyukSecenek(
    BuildContext context, {
    required IconData ikon,
    required String etiket,
    required String alt,
    required bool acik,
    required List<Color> gecis,
    required _MedyaKaynagi kaynak,
  }) {
    return Opacity(
      opacity: acik ? 1 : 0.45,
      child: Semantics(
        button: true,
        label: '$etiket, $alt',
        excludeSemantics: true,
        child: _Basilabilir(
          onTap: () => Navigator.pop(context, kaynak),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: gecis,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(ikon, size: 26, color: Colors.white),
                ),
                const SizedBox(height: 12),
                Text(
                  etiket,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  alt,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
