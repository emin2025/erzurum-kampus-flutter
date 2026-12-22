import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/kampus_ipucu.dart';
import 'package:flutter/material.dart';

import '../bilesenler/not_ortak.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Ders notları tanıtımı (ilk girişte bir kez) ve "Nasıl çalışır?" rehberi
// ─────────────────────────────────────────────────────────────────────────────

abstract final class NotlarTanitimi {
  static const anahtar = 'notlar.tanitim.v1';

  /// Kullanıcı tanıtımı daha önce görmediyse açar.
  static Future<void> gerekirseGoster(BuildContext context) async {
    await KapatilanIpuclari.yukle();
    if (KapatilanIpuclari.durum(anahtar) == true || !context.mounted) return;
    await goster(context);
  }

  static Future<void> goster(BuildContext context) async {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => const _TanitimEkrani(),
        transitionsBuilder: (_, anim, _, child) {
          final egri = CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: egri,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(egri),
              child: child,
            ),
          );
        },
      ),
    );
    await KapatilanIpuclari.kapat(anahtar);
  }
}

class _Sayfa {
  const _Sayfa({
    required this.ust,
    required this.baslik,
    required this.metin,
    required this.cizim,
  });
  final String ust;
  final String baslik;
  final String metin;
  final Widget cizim;
}

class _TanitimEkrani extends StatefulWidget {
  const _TanitimEkrani();

  @override
  State<_TanitimEkrani> createState() => _TanitimEkraniState();
}

class _TanitimEkraniState extends State<_TanitimEkrani> {
  final _sayfalar = PageController();
  int _aktif = 0;

  static const _icerik = [
    _Sayfa(
      ust: 'DERS NOTLARI',
      baslik: 'Kampüsün ortak defteri',
      metin:
          'Üniversitendeki öğrencilerin paylaştığı ders notlarını bul; '
          'kendi notlarını ücretsiz paylaş ya da sat.',
      cizim: _KartYelpazesi(),
    ),
    _Sayfa(
      ust: 'İKİ ÇEŞİT NOT',
      baslik: 'Ücretsiz ya da satılık',
      metin:
          'Ücretsiz notları hemen açıp okuyabilirsin. Satılık notlarda '
          'önizleme sayfalarını görürsün; notun tamamı satın alınca açılır.',
      cizim: _IkiTur(),
    ),
    _Sayfa(
      ust: 'SATIN ALMA',
      baslik: 'Üç adımda notun sende',
      metin:
          'Talebini gönder, satıcıyla mesajlaşıp ödemeyi aranızda ayarla. '
          'Satıcı onaylayınca not açılır ve Notlarım\'da hep seninle kalır.',
      cizim: _Adimlar(),
    ),
    _Sayfa(
      ust: 'PAYLAŞ, KAZAN',
      baslik: 'Emeğin değerini bulsun',
      metin:
          'PDF ya da fotoğraf yükle, ücretsiz paylaş veya fiyatını sen belirle. '
          'Satılık notunda yalnızca seçtiğin sayfalar önizlemede görünür, gerisi kilitli kalır.',
      cizim: _Kilitli(),
    ),
    _Sayfa(
      ust: 'GÜVEN',
      baslik: 'Güvenle al, güvenle sat',
      metin:
          'Ödeme uygulama dışında, satıcıyla aranızda yapılır. Önce önizlemeye ve '
          'satıcının puanına bak; bir sorun olursa notun sayfasından bize bildir.',
      cizim: _Kalkan(),
    ),
  ];

  bool get _son => _aktif == _icerik.length - 1;

  void _ileri() {
    if (_son) {
      Navigator.pop(context);
      return;
    }
    _sayfalar.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _sayfalar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ust = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: context.kcBg,
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: _sayfalar,
                  itemCount: _icerik.length,
                  onPageChanged: (i) => setState(() => _aktif = i),
                  itemBuilder: (_, i) {
                    final s = _icerik[i];
                    return Column(
                      children: [
                        Expanded(
                          flex: 11,
                          child: Container(
                            width: double.infinity,
                            padding: EdgeInsets.fromLTRB(20, ust + 48, 20, 16),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Color(0xFF1E1B4B),
                                  Color(0xFF312E81),
                                  Color(0xFF4F46E5),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.vertical(
                                bottom: Radius.circular(36),
                              ),
                            ),
                            // Kısa ekranda çizim taşmak yerine küçülür.
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: s.cizim,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 8,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(28, 30, 28, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.ust,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.4,
                                    color: context.kcVurgu,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  s.baslik,
                                  style: TextStyle(
                                    fontSize: 27,
                                    height: 1.15,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.6,
                                    color: context.kcText,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  s.metin,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    height: 1.55,
                                    color: context.kcSub,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 16),
                  child: Row(
                    children: [
                      Row(
                        children: List.generate(_icerik.length, (i) {
                          final secili = i == _aktif;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            margin: const EdgeInsets.only(right: 6),
                            width: secili ? 22 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: secili ? AppColors.accent : context.kcBord,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          );
                        }),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: _son ? 170 : 128,
                        child: NotButonu(
                          etiket: _son ? 'Notlara göz at' : 'Devam',
                          ikon: _son ? Icons.arrow_forward_rounded : null,
                          onPressed: _ileri,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            top: ust + 6,
            right: 12,
            child: AnimatedOpacity(
              opacity: _son ? 0 : 1,
              duration: const Duration(milliseconds: 160),
              child: TextButton(
                onPressed: _son ? null : () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white.withValues(alpha: 0.85),
                  minimumSize: const Size(56, 44),
                ),
                child: const Text(
                  'Atla',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Çizimler: yalnızca simgeler ve kartlarla, uygulamanın kendi diliyle ─────

class _CamKart extends StatelessWidget {
  const _CamKart({required this.child, this.genislik, this.dolgu = 14});
  final Widget child;
  final double? genislik;
  final double dolgu;

  @override
  Widget build(BuildContext context) => Container(
    width: genislik,
    padding: EdgeInsets.all(dolgu),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
    ),
    child: child,
  );
}

class _Cizgi extends StatelessWidget {
  const _Cizgi(this.genislik, {this.koyu = false});
  final double genislik;
  final bool koyu;

  @override
  Widget build(BuildContext context) => Container(
    width: genislik,
    height: 7,
    margin: const EdgeInsets.only(top: 7),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: koyu ? 0.75 : 0.35),
      borderRadius: BorderRadius.circular(4),
    ),
  );
}

class _MiniNot extends StatelessWidget {
  const _MiniNot({required this.renk, required this.harf});
  final List<Color> renk;
  final String harf;

  @override
  Widget build(BuildContext context) => Container(
    width: 112,
    height: 148,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: renk,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.25),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          harf,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 30,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        ),
        const Spacer(),
        const _Cizgi(70, koyu: true),
        const _Cizgi(50),
        const _Cizgi(60),
      ],
    ),
  );
}

class _KartYelpazesi extends StatelessWidget {
  const _KartYelpazesi();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 280,
      height: 200,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: const Offset(-78, 14),
            child: Transform.rotate(
              angle: -0.2,
              child: _MiniNot(renk: NotRenkleri.kapak('Fizik'), harf: 'Fİ'),
            ),
          ),
          Transform.translate(
            offset: const Offset(78, 14),
            child: Transform.rotate(
              angle: 0.2,
              child: _MiniNot(renk: NotRenkleri.kapak('Kimya'), harf: 'KM'),
            ),
          ),
          const _MiniNot(
            renk: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
            harf: 'MT',
          ),
        ],
      ),
    );
  }
}

class _IkiTur extends StatelessWidget {
  const _IkiTur();

  Widget _kart(IconData ikon, String ust, String alt, Color vurgu) => _CamKart(
    genislik: 132,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: vurgu,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(ikon, color: Colors.white, size: 22),
        ),
        const SizedBox(height: 14),
        Text(
          ust,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          alt,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 12.5,
          ),
        ),
        const _Cizgi(80),
        const _Cizgi(56),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      _kart(
        Icons.lock_open_rounded,
        'Ücretsiz',
        'Hemen aç',
        const Color(0xFF10B981),
      ),
      const SizedBox(width: 14),
      Transform.translate(
        offset: const Offset(0, 18),
        child: _kart(
          Icons.sell_rounded,
          '75 ₺',
          'Önizle, satın al',
          const Color(0xFF8B5CF6),
        ),
      ),
    ],
  );
}

class _Adimlar extends StatelessWidget {
  const _Adimlar();

  Widget _adim(int no, IconData ikon, String metin, {bool son = false}) => Row(
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: son
              ? const Color(0xFF10B981)
              : Colors.white.withValues(alpha: 0.18),
          shape: BoxShape.circle,
        ),
        child: Icon(ikon, color: Colors.white, size: 21),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          metin,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      Text(
        '$no',
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.4),
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => _CamKart(
    genislik: 290,
    dolgu: 18,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _adim(1, Icons.send_rounded, 'Talep gönder'),
        const SizedBox(height: 14),
        _adim(2, Icons.chat_bubble_rounded, 'Mesajlaş, ödemeyi ayarla'),
        const SizedBox(height: 14),
        _adim(
          3,
          Icons.lock_open_rounded,
          'Satıcı onaylar, not açılır',
          son: true,
        ),
      ],
    ),
  );
}

class _Kilitli extends StatelessWidget {
  const _Kilitli();

  Widget _sayfa({required bool acik}) => Container(
    width: 64,
    height: 86,
    margin: const EdgeInsets.symmetric(horizontal: 5),
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: acik ? 0.9 : 0.14),
      borderRadius: BorderRadius.circular(10),
    ),
    child: acik
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(
              5,
              (i) => Container(
                width: i.isEven ? 40 : 30,
                height: 5,
                margin: const EdgeInsets.only(bottom: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          )
        : Icon(
            Icons.lock_rounded,
            color: Colors.white.withValues(alpha: 0.85),
            size: 22,
          ),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _sayfa(acik: true),
          _sayfa(acik: true),
          _sayfa(acik: false),
          _sayfa(acik: false),
        ],
      ),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.visibility_rounded, color: Colors.white, size: 16),
            SizedBox(width: 6),
            Text(
              '2 sayfa önizleme · 14 sayfa kilitli',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _Kalkan extends StatelessWidget {
  const _Kalkan();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.2),
            width: 1.5,
          ),
        ),
        child: const Icon(
          Icons.verified_user_rounded,
          color: Colors.white,
          size: 46,
        ),
      ),
      const SizedBox(height: 18),
      const _CamKart(
        dolgu: 12,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, color: NotRenkleri.yildiz, size: 18),
            SizedBox(width: 4),
            Text(
              '4,8',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
            SizedBox(width: 14),
            Icon(Icons.flag_rounded, color: Colors.white, size: 17),
            SizedBox(width: 4),
            Text(
              'Sorun bildir',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Rehber: sık sorulanlar
// ─────────────────────────────────────────────────────────────────────────────

class NotlarRehberiEkrani extends StatelessWidget {
  const NotlarRehberiEkrani({super.key});

  static const _bolumler = <(String, IconData, List<(String, String)>)>[
    (
      'Not bulmak',
      Icons.search_rounded,
      [
        (
          'Notu nasıl bulurum?',
          'Üstteki arama kutusuna dersin, konunun ya da bölümün adını yaz. '
              'Ücretsiz / Satılık seçenekleriyle listeyi daraltabilirsin.',
        ),
        (
          'Aradığım not yoksa?',
          'Notlar sayfasındaki "İstek aç"a dokunup dersi yaz. Notu olan biri '
              'paylaştığında sana bildirim gelir. "İstekleri gör" ile başkalarının '
              'aradığı notlara da bakabilirsin.',
        ),
      ],
    ),
    (
      'Satın almak',
      Icons.shopping_bag_rounded,
      [
        (
          'Satılık notu nasıl alırım?',
          'Notun sayfasında "Satın almak istiyorum"a dokun ve talebini gönder. '
              'Satıcıyla uygulama içinden mesajlaşıp ödemeyi ayarlayın. Satıcı talebini '
              'onayladığında not hemen açılır.',
        ),
        (
          'Ödemeyi nasıl yaparım?',
          'Ödeme uygulama dışında, satıcıyla aranızda yapılır (elden, havale vb.). '
              'Önce önizleme sayfalarına ve satıcının puanına bak; konuşmaları uygulama '
              'içinde yaparsan bir sorun olduğunda kayıt elinde olur.',
        ),
        (
          'Aldığım notlar nerede?',
          'Notlar sayfasındaki Notlarım > Aldıklarım bölümünde. Satıcı notu sonradan '
              'yayından kaldırsa bile senin erişimin devam eder.',
        ),
        (
          'Ödeme yaptım ama not açılmadı',
          'Önce satıcıya yaz. Yanıt alamazsan notun sayfasındaki menüden '
              '"Şikâyet et" > "Ödeme yaptım, erişim açılmadı"yı seç; ekibimiz inceler.',
        ),
        (
          'Notla ilgili sorun var',
          'Aldığın not tarif edilenden farklıysa ya da eksikse notun sayfasından '
              '"Sorun bildir"e dokun. Farklı alıcılardan sorun bildirimi alan satıcıların '
              'profilinde uyarı görünür.',
        ),
      ],
    ),
    (
      'Paylaşmak ve satmak',
      Icons.upload_rounded,
      [
        (
          'Nasıl not paylaşırım?',
          '"Not paylaş" butonuna dokun; PDF ya da fotoğraf seç, ders bilgilerini gir, '
              'ücretsiz mi satılık mı olacağını belirle. Birkaç adımda yayında.',
        ),
        (
          'Satılık notumu kimler görür?',
          'Herkes yalnızca önizleme sayfalarını görür. PDF notlarda önizleme görsellerini '
              'sen seçersin; fotoğraf notlarda ilk birkaç sayfa açık, gerisi kilitli kalır. '
              'Notun tamamı yalnızca onayladığın alıcılara açılır.',
        ),
        (
          'Talepleri nasıl onaylarım?',
          'Notunun sayfasında "Talepler"e dokun. Ödemeyi aldıktan sonra "Onayla" de; '
              'not o kişiye hemen açılır. Onay geri alınamaz, ödemeyi almadan onaylama.',
        ),
        (
          'Notumu silebilir miyim?',
          'Kimse almadıysa silebilirsin. Notunu alan öğrenciler varsa silmek yerine '
              'yayından kaldırırsın: yeni kimse göremez ama alanların erişimi sürer.',
        ),
      ],
    ),
    (
      'Kurallar',
      Icons.gavel_rounded,
      [
        (
          'Neleri paylaşamam?',
          'Başkasına ait içerikleri izinsiz, sınav sorularını kurallara aykırı biçimde, '
              'kişisel bilgi içeren ya da uygunsuz içerikleri paylaşma. Şikâyet edilen '
              'notları ekibimiz inceler ve gerekirse kaldırır.',
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.kcBg,
      appBar: AppBar(
        title: const Text(
          'Nasıl çalışır?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: context.kcSurf,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF312E81), Color(0xFF4F46E5)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ders notları rehberi',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Kısa tanıtımı yeniden izleyebilirsin.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: () => NotlarTanitimi.goster(context),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('İzle'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primaryLight,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final (baslik, ikon, sorular) in _bolumler) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
              child: Row(
                children: [
                  Icon(ikon, size: 18, color: context.kcVurgu),
                  const SizedBox(width: 8),
                  Text(
                    baslik,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: context.kcText,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: context.kcSurf,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: context.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : AppColors.border,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (i, (soru, cevap)) in sorular.indexed) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        color: context.kcBord.withValues(alpha: 0.5),
                      ),
                    Theme(
                      data: Theme.of(
                        context,
                      ).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          16,
                        ),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        iconColor: context.kcVurgu,
                        title: Text(
                          soru,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: context.kcText,
                          ),
                        ),
                        children: [
                          Text(
                            cevap,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.55,
                              color: context.kcSub,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
