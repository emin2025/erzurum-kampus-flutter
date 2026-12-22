import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/kampus_ipucu.dart';
import 'package:erzurum_kampus/widgets/kampus_toast.dart';
import 'package:erzurum_kampus/widgets/kampus_ton.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../bilesenler/not_goruntuleyici.dart';
import '../bilesenler/not_ortak.dart';
import '../ders_notu.dart';
import '../not_servisi.dart';
import 'not_duzenle_ekrani.dart';
import 'not_talepleri_ekrani.dart';

const _paylasimAdresi = 'https://etucampusapp.web.app/note?noteId=';

/// Notun sayfası. Görünüm role ve talebin durumuna göre değişir:
/// ücretsiz not, satıcı, alıcı (talep yok / bekliyor / onaylandı / reddedildi).
class NotDetayEkrani extends StatefulWidget {
  const NotDetayEkrani({super.key, required this.notId, this.ilk});

  final String notId;

  /// Listeden gelindiyse not hemen gösterilir, canlı hali arkadan gelir.
  final DersNotu? ilk;

  @override
  State<NotDetayEkrani> createState() => _NotDetayEkraniState();
}

class _NotDetayEkraniState extends State<NotDetayEkrani> {
  static const _ustBoy = 372.0;
  static const _yavas = 'Bağlantın yavaş; internet gelince tamamlanacak.';

  /// Satıcıya yazarken hazır cümle aynı not için bir kez verilir.
  static final _taslakVerilenler = <String>{};

  final _servis = NotServisi.instance;
  late Stream<DersNotu?> _notAkisi;
  late Stream<NotTalebi?> _talepAkisi;
  late Stream<bool> _begeniAkisi;
  late Stream<NotDegerlendirmesi?> _degerlendirmemAkisi;

  final _kaydirma = ScrollController();

  /// Kapak yukarı kayıp kaybolduğunda üst çubukta notun adı belirir.
  final _daraldi = ValueNotifier(false);

  bool? _yerelBegeni;
  bool _mesgul = false;
  NotIcerigi? _icerik;

  String? get _uid => _servis.uid;

  @override
  void initState() {
    super.initState();
    _bagla();
    _kaydirma.addListener(
      () => _daraldi.value = _kaydirma.offset > _ustBoy - kToolbarHeight - 24,
    );
  }

  @override
  void dispose() {
    _kaydirma.dispose();
    _daraldi.dispose();
    super.dispose();
  }

  void _bagla() {
    _notAkisi = _servis.notuDinle(widget.notId);
    _talepAkisi = _servis.talebimiDinle(widget.notId);
    _begeniAkisi = _servis.begendimMi(widget.notId);
    _degerlendirmemAkisi = _servis.degerlendirmemiDinle(widget.notId);
  }

  // ── Ekran ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DersNotu?>(
      stream: _notAkisi,
      initialData: widget.ilk,
      builder: (context, s) {
        // Bağlantı koparsa listeden gelen hali ekranda kalır.
        final not = s.data ?? (s.hasError ? widget.ilk : null);
        if (not == null) {
          if (s.hasError) {
            return _BosSayfa(
              child: KampusDurum.hata(
                hata: s.error,
                baslik: 'Not açılamadı',
                tekrar: () => setState(_bagla),
              ),
            );
          }
          if (s.connectionState == ConnectionState.waiting) {
            return const _BosSayfa(
              child: CircularProgressIndicator(color: AppColors.accent),
            );
          }
          return _BosSayfa(
            child: KampusDurum(
              ikon: Icons.search_off_rounded,
              baslik: 'Bu not artık yok',
              mesaj: 'Sahibi notu silmiş olabilir.',
              aksiyonEtiketi: 'Geri dön',
              aksiyonIkonu: Icons.arrow_back_rounded,
              aksiyon: () => Navigator.maybePop(context),
            ),
          );
        }
        return StreamBuilder<NotTalebi?>(
          stream: _talepAkisi,
          builder: (context, t) => StreamBuilder<NotDegerlendirmesi?>(
            stream: _degerlendirmemAkisi,
            builder: (context, d) => _sayfa(
              not,
              talep: t.data,
              talepHazir:
                  t.connectionState != ConnectionState.waiting || t.hasData,
              degerlendirmem: d.data,
            ),
          ),
        );
      },
    );
  }

  Widget _sayfa(
    DersNotu not, {
    NotTalebi? talep,
    required bool talepHazir,
    NotDegerlendirmesi? degerlendirmem,
  }) {
    final benim = not.sahibi(_uid);
    final durum = talep?.durum ?? TalepDurumu.yok;
    final erisim = not.ucretsiz || benim || durum == TalepDurumu.onaylandi;

    return Scaffold(
      backgroundColor: context.kcBg,
      body: CustomScrollView(
        controller: _kaydirma,
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: _ustBoy,
            centerTitle: false,
            titleSpacing: 6,
            title: ValueListenableBuilder<bool>(
              valueListenable: _daraldi,
              builder: (_, gorunur, child) => AnimatedOpacity(
                opacity: gorunur ? 1 : 0,
                duration: const Duration(milliseconds: 160),
                child: child,
              ),
              child: Text(
                not.baslik,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            backgroundColor: const Color(0xFF1E1B4B),
            surfaceTintColor: Colors.transparent,
            foregroundColor: Colors.white,
            systemOverlayStyle: SystemUiOverlayStyle.light,
            leading: const _CamDugme(geri: true),
            actions: [
              if (!benim) _begeniDugmesi(),
              _CamDugme(
                ikon: Icons.ios_share_rounded,
                ipucu: 'Paylaş',
                onTap: () => _paylas(not),
              ),
              _CamDugme(
                ikon: Icons.more_horiz_rounded,
                ipucu: 'Diğer',
                onTap: () => _secenekler(not, durum),
              ),
              const SizedBox(width: 8),
            ],
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: _Galeri(not: not, erisim: erisim),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Baslik(not: not),
                  const SizedBox(height: 18),
                  _Sayilar(not: not),
                  ..._durumBandi(not, durum, benim, erisim),
                  if (not.aciklama.trim().isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const NotBolumBasligi('Açıklama'),
                    _AcilirMetin(not.aciklama.trim()),
                  ],
                  if (not.etiketler.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [for (final e in not.etiketler) _Etiket(e)],
                    ),
                  ],
                  const SizedBox(height: 24),
                  _BuNotta(not: not, erisim: erisim),
                  const SizedBox(height: 24),
                  const NotBolumBasligi('Paylaşan'),
                  _SaticiKarti(not: not),
                  if (not.satilik &&
                      !benim &&
                      durum != TalepDurumu.onaylandi) ...[
                    const SizedBox(height: 16),
                    const KampusIpucu(
                      baslik: 'Güvenli alışveriş için',
                      mesaj:
                          'Ödemeyi uygulama dışında satıcıyla aranızda yaparsın. Önce '
                          'önizlemeye ve satıcının puanına bak; konuşmaları uygulama içinden '
                          'yaparsan bir sorun olduğunda kayıt elinde olur.',
                      ton: KampusTon.bilgi,
                      ikon: Icons.shield_rounded,
                      hatirlaAnahtari: 'notlar.detay.guvenli_alisveris',
                      yogun: true,
                    ),
                  ],
                  // Ücretsiz notta puan verilmez; boş bir bölüm gösterilmez.
                  if (not.satilik || not.degerlendirmeSayisi > 0) ...[
                    const SizedBox(height: 28),
                    _Degerlendirmeler(not: not, benimki: degerlendirmem),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _EylemCubugu(
        children: _eylemler(not, durum, benim, talepHazir, degerlendirmem),
      ),
    );
  }

  Widget _begeniDugmesi() => StreamBuilder<bool>(
    stream: _begeniAkisi,
    builder: (context, s) {
      final sunucu = s.data ?? false;
      final begendim = _yerelBegeni ?? sunucu;
      return _CamDugme(
        ikon: begendim ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        renk: begendim ? const Color(0xFFFB7185) : null,
        ipucu: begendim ? 'Beğeniyi kaldır' : 'Beğen',
        onTap: () => _begen(begendim),
      );
    },
  );

  List<Widget> _durumBandi(
    DersNotu not,
    TalepDurumu durum,
    bool benim,
    bool erisim,
  ) {
    KampusIpucu? bant;
    if (benim) {
      if (!not.yayinda) {
        bant = KampusIpucu(
          baslik: 'Bu not yayında değil',
          mesaj:
              'Listelerde ve aramada görünmüyor, yeni talep almıyor. '
              'Daha önce alanların erişimi sürüyor.',
          ton: KampusTon.uyari,
          ikon: Icons.visibility_off_rounded,
          yogun: true,
          aksiyonlar: [
            KampusIpucuAksiyonu(
              etiket: 'Yayına al',
              ikon: Icons.publish_rounded,
              vurgulu: true,
              onTap: () => _yayin(not, yayinda: true),
            ),
          ],
        );
      } else if (not.satilik && not.talepSayisi > 0) {
        bant = KampusIpucu(
          baslik: '${not.talepSayisi} bekleyen talep var',
          mesaj:
              'Ödemesini aldığın talepleri onayla; not o kişiye hemen açılır.',
          ton: KampusTon.bilgi,
          ikon: Icons.mark_email_unread_rounded,
          yogun: true,
          aksiyonlar: [
            KampusIpucuAksiyonu(
              etiket: 'Talepleri gör',
              vurgulu: true,
              onTap: () => _talepler(not),
            ),
          ],
        );
      }
    } else if (not.satilik) {
      bant = switch (durum) {
        TalepDurumu.bekliyor => KampusIpucu(
          baslik: 'Talebin satıcıda',
          mesaj:
              'Satıcıyla mesajlaşıp ödemeyi ayarlayın. Satıcı onaylayınca not burada açılacak.',
          ton: KampusTon.bilgi,
          ikon: Icons.hourglass_top_rounded,
          yogun: true,
        ),
        TalepDurumu.onaylandi => const KampusIpucu(
          baslik: 'Bu not artık senin',
          mesaj:
              'İstediğin zaman Notlarım > Aldıklarım bölümünden açabilirsin.',
          ton: KampusTon.basari,
          ikon: Icons.verified_rounded,
          yogun: true,
        ),
        TalepDurumu.reddedildi => const KampusIpucu(
          baslik: 'Satıcı talebini onaylamadı',
          mesaj:
              'Bir yanlışlık olduğunu düşünüyorsan satıcıya yaz ya da yeniden talep et.',
          ton: KampusTon.uyari,
          ikon: Icons.info_rounded,
          yogun: true,
        ),
        TalepDurumu.yok when !not.yayinda => const KampusIpucu(
          baslik: 'Bu not şu an satışta değil',
          mesaj: 'Satıcı notu yayından kaldırmış.',
          ton: KampusTon.bilgi,
          ikon: Icons.visibility_off_rounded,
          yogun: true,
        ),
        _ => null,
      };
    }
    return bant == null ? const [] : [const SizedBox(height: 16), bant];
  }

  List<Widget> _eylemler(
    DersNotu not,
    TalepDurumu durum,
    bool benim,
    bool talepHazir,
    NotDegerlendirmesi? degerlendirmem,
  ) {
    Widget ana(
      String etiket,
      VoidCallback? onTap, {
      IconData? ikon,
      Color? renk,
    }) => Expanded(
      flex: 3,
      child: NotButonu(
        etiket: etiket,
        ikon: ikon,
        onPressed: onTap,
        yukleniyor: _mesgul,
        renk: renk,
      ),
    );
    Widget ikincil(String etiket, VoidCallback? onTap, {IconData? ikon}) =>
        Expanded(
          flex: 2,
          child: NotButonu(
            etiket: etiket,
            ikon: ikon,
            ikincil: true,
            onPressed: _mesgul ? null : onTap,
          ),
        );
    const bosluk = SizedBox(width: 10);
    final acEtiketi = not.fotografli ? 'Sayfaları gör' : 'PDF\'i aç';
    final acIkonu = not.fotografli
        ? Icons.photo_library_rounded
        : Icons.picture_as_pdf_rounded;

    if (benim) {
      if (not.satilik) {
        return [
          ikincil('Notu aç', () => _ac(not)),
          bosluk,
          ana(
            not.talepSayisi > 0 ? 'Talepler (${not.talepSayisi})' : 'Talepler',
            () => _talepler(not),
            ikon: Icons.inbox_rounded,
          ),
        ];
      }
      return [
        ikincil('Düzenle', () => _duzenle(not), ikon: Icons.edit_rounded),
        bosluk,
        ana(acEtiketi, () => _ac(not), ikon: acIkonu),
      ];
    }
    if (not.ucretsiz) return [ana(acEtiketi, () => _ac(not), ikon: acIkonu)];
    if (!talepHazir) {
      return [
        const Expanded(
          child: NotButonu(etiket: '', onPressed: null, yukleniyor: true),
        ),
      ];
    }

    switch (durum) {
      case TalepDurumu.yok:
        if (!not.yayinda) return [ana('Şu an satışta değil', null)];
        return [
          _FiyatKutusu(fiyat: not.fiyat),
          bosluk,
          ana(
            'Satın almak istiyorum',
            () => _talepEt(not),
            ikon: Icons.shopping_bag_rounded,
          ),
        ];
      case TalepDurumu.bekliyor:
        return [
          ikincil('Geri çek', () => _geriCek(not)),
          bosluk,
          ana(
            'Satıcıya yaz',
            () => _sohbet(not, durum),
            ikon: Icons.chat_bubble_rounded,
          ),
        ];
      case TalepDurumu.onaylandi:
        return [
          if (degerlendirmem == null)
            ikincil(
              'Değerlendir',
              () => _degerlendir(not),
              ikon: Icons.star_rounded,
            )
          else
            ikincil('Satıcıya yaz', () => _sohbet(not, durum)),
          bosluk,
          ana(
            acEtiketi,
            () => _ac(not),
            ikon: acIkonu,
            renk: const Color(0xFF059669),
          ),
        ];
      case TalepDurumu.reddedildi:
        return [
          ikincil('Satıcıya yaz', () => _sohbet(not, durum)),
          if (not.yayinda) ...[
            bosluk,
            ana(
              'Tekrar talep et',
              () => _talepEt(not),
              ikon: Icons.refresh_rounded,
            ),
          ],
        ];
    }
  }

  // ── İşlemler ───────────────────────────────────────────────────────────────

  bool _girisVar() {
    if (_uid != null) return true;
    KampusToast.bilgi('Önce giriş yapmalısın', context: context);
    return false;
  }

  Future<void> _mesgulIken(Future<void> Function() islem) async {
    if (_mesgul) return;
    setState(() => _mesgul = true);
    try {
      await islem();
    } finally {
      if (mounted) setState(() => _mesgul = false);
    }
  }

  Future<void> _begen(bool simdi) async {
    if (!_girisVar()) return;
    HapticFeedback.lightImpact();
    setState(() => _yerelBegeni = !simdi);
    try {
      await _servis.begen(widget.notId, begeni: !simdi);
    } catch (e) {
      if (!mounted) return;
      setState(() => _yerelBegeni = simdi);
      KampusToast.hata(
        'Beğeni kaydedilemedi',
        mesaj: DostcaHata.metin(e),
        context: context,
      );
    }
  }

  Future<void> _ac(DersNotu not) => _mesgulIken(() async {
    try {
      final icerik = _icerik ?? await _servis.icerigiGetir(not);
      if (!mounted) return;
      if (icerik == null || icerik.bos) {
        KampusToast.bilgi(
          'Erişimin hazırlanıyor',
          mesaj: 'Satıcı yeni onayladıysa birkaç saniye sonra tekrar dene.',
          context: context,
        );
        return;
      }
      _icerik = icerik;
      _servis.indirildi(not);
      if (not.fotografli) {
        // Beklenmez: açıcı kapanırken alttaki düğme "yükleniyor" görünmesin.
        unawaited(
          NotGoruntuleyici.ac(
            context,
            resimler: icerik.resimler,
            baslik: not.baslik,
          ),
        );
      } else {
        await _pdfAc(icerik.pdfUrl!);
      }
    } catch (e) {
      if (mounted) {
        KampusToast.hata(
          'Not açılamadı',
          mesaj: DostcaHata.metin(e),
          context: context,
        );
      }
    }
  });

  Future<void> _pdfAc(String url) async {
    final uri = Uri.tryParse(url);
    // iPhone PDF'i uygulamadan çıkmadan gösterir; Android'de telefonun kendi
    // tarayıcısı ya da PDF uygulaması açılır.
    final kipler = [
      if (defaultTargetPlatform == TargetPlatform.iOS)
        LaunchMode.inAppBrowserView,
      LaunchMode.externalApplication,
      LaunchMode.platformDefault,
    ];
    if (uri != null) {
      for (final kip in kipler) {
        try {
          if (await launchUrl(uri, mode: kip)) return;
        } catch (e) {
          debugPrint('PDF açılamadı ($kip): $e');
        }
      }
    }
    if (!mounted) return;
    KampusToast.hata(
      'PDF açılamadı',
      mesaj: 'Telefonunda PDF açabilen bir uygulama olduğundan emin ol.',
      context: context,
    );
  }

  Future<void> _talepEt(DersNotu not) async {
    if (!_girisVar()) return;
    final mesaj = await notSayfasiAc<String>(
      context,
      baslik: 'Notu satın al',
      // Bölünmez boşluk: "120" ile "₺" ayrı satırlara düşmesin.
      aciklama:
          '${not.baslik} · '
          '${NotBicim.fiyat(not.fiyat).replaceAll(' ', '\u00A0')}',
      icerik: (_) => const _TalepFormu(),
    );
    if (mesaj == null || !mounted) return;
    // Bildirimdeki düğmeye bu sayfa kapandıktan sonra da basılabilir.
    final nav = Navigator.of(context);
    await _mesgulIken(() async {
      try {
        final ulasti = await _servis.talepEt(not, mesaj: mesaj);
        KampusToast.basari(
          ulasti ? 'Talebin satıcıya iletildi' : 'Talebin sırada',
          mesaj: ulasti
              ? 'Şimdi satıcıyla mesajlaşıp ödemeyi ayarlayabilirsin.'
              : 'Bağlantın yavaş; talebin internet gelince satıcıya iletilecek.',
          aksiyonEtiketi: 'Satıcıya yaz',
          aksiyon: () => nav.push(_sohbetSayfasi(not, TalepDurumu.bekliyor)),
        );
      } catch (e) {
        if (mounted) {
          KampusToast.hata(
            'Talep gönderilemedi',
            mesaj: DostcaHata.metin(e),
            context: context,
          );
        }
      }
    });
  }

  Future<void> _geriCek(DersNotu not) async {
    final evet = await notOnayi(
      context,
      baslik: 'Talebi geri çek?',
      mesaj:
          'Satıcının listesinden kalkar. İstersen daha sonra yeniden talep edebilirsin.',
      onay: 'Geri çek',
      tehlikeli: true,
    );
    if (!evet || !mounted) return;
    await _mesgulIken(() async {
      try {
        final ulasti = await _servis.talebiGeriCek(not.id);
        KampusToast.bilgi(
          'Talebin geri çekildi',
          mesaj: ulasti ? null : _yavas,
        );
      } catch (e) {
        if (mounted) {
          KampusToast.hata(
            'Geri çekilemedi',
            mesaj: DostcaHata.metin(e),
            context: context,
          );
        }
      }
    });
  }

  Future<void> _degerlendir(DersNotu not) async {
    final sonuc = await notSayfasiAc<(int, String)>(
      context,
      baslik: 'Notu değerlendir',
      aciklama:
          'Puanın satıcının profilinde de görünür ve diğer öğrencilere yol gösterir.',
      icerik: (_) => const _DegerlendirmeFormu(),
    );
    if (sonuc == null || !mounted) return;
    await _mesgulIken(() async {
      try {
        final ulasti = await _servis.degerlendir(
          not,
          yildiz: sonuc.$1,
          yorum: sonuc.$2,
        );
        KampusToast.basari(
          'Teşekkürler!',
          mesaj: ulasti ? 'Değerlendirmen kaydedildi.' : _yavas,
        );
      } catch (e) {
        if (mounted) {
          KampusToast.hata(
            'Kaydedilemedi',
            mesaj: DostcaHata.metin(e),
            context: context,
          );
        }
      }
    });
  }

  Future<void> _sorunBildir(DersNotu not) async {
    final sonuc = await notSayfasiAc<(String, String)>(
      context,
      baslik: 'Sorun bildir',
      aciklama:
          'Aldığın notla ilgili sorunu ekibimiz inceler. Farklı alıcılardan sorun '
          'bildirimi alan satıcıların profilinde uyarı görünür.',
      icerik: (_) => const _SebepFormu(
        sebepler: [
          'İçerik açıklamayla uyuşmuyor',
          'Sayfalar eksik ya da okunmuyor',
          'Not başka birine ait',
          'Başka bir sorun',
        ],
        dugme: 'Bildir',
      ),
    );
    if (sonuc == null || !mounted) return;
    try {
      final yeni = await _servis.sorunBildir(
        not,
        sebep: sonuc.$1,
        aciklama: sonuc.$2,
      );
      if (!mounted) return;
      yeni
          ? KampusToast.basari(
              'Bildirimin alındı',
              mesaj: 'Ekibimiz inceleyecek.',
              context: context,
            )
          : KampusToast.bilgi(
              'Bu not için zaten bildirim yapmışsın',
              mesaj: 'İnceleme sürüyor.',
              context: context,
            );
    } catch (e) {
      if (mounted) {
        KampusToast.hata(
          'Gönderilemedi',
          mesaj: DostcaHata.metin(e),
          context: context,
        );
      }
    }
  }

  Future<void> _sikayetEt(DersNotu not, TalepDurumu durum) async {
    if (!_girisVar()) return;
    final sonuc = await notSayfasiAc<(String, String)>(
      context,
      baslik: 'Notu şikâyet et',
      aciklama:
          'Şikâyetin gizli kalır; ekibimiz inceleyip gerekirse notu kaldırır.',
      icerik: (_) => _SebepFormu(
        sebepler: [
          if (not.satilik && durum != TalepDurumu.onaylandi)
            'Ödeme yaptım, erişim açılmadı',
          'Başkasına ait içerik / telif',
          'Uygunsuz içerik',
          'Yanıltıcı başlık ya da açıklama',
          'Kişisel bilgi içeriyor',
          'Diğer',
        ],
        dugme: 'Şikâyet et',
      ),
    );
    if (sonuc == null || !mounted) return;
    try {
      final yeni = await _servis.sikayetEt(
        not,
        sebep: sonuc.$1,
        aciklama: sonuc.$2,
      );
      if (!mounted) return;
      yeni
          ? KampusToast.basari(
              'Şikâyetin alındı',
              mesaj: 'Ekibimiz en kısa sürede inceleyecek.',
              context: context,
            )
          : KampusToast.bilgi(
              'Bu notu zaten şikâyet etmişsin',
              mesaj: 'İnceleme sürüyor.',
              context: context,
            );
    } catch (e) {
      if (mounted) {
        KampusToast.hata(
          'Gönderilemedi',
          mesaj: DostcaHata.metin(e),
          context: context,
        );
      }
    }
  }

  Future<void> _yayin(
    DersNotu not, {
    required bool yayinda,
    bool sorma = false,
  }) async {
    if (!yayinda && !sorma) {
      final evet = await notOnayi(
        context,
        baslik: 'Yayından kaldır?',
        mesaj:
            'Not listelerde ve aramada görünmez, yeni talep almaz. Notu alanların '
            'erişimi sürer. İstediğin zaman yeniden yayına alabilirsin.',
        onay: 'Kaldır',
        ikon: Icons.visibility_off_rounded,
      );
      if (!evet || !mounted) return;
    }
    await _mesgulIken(() async {
      try {
        final ulasti = await _servis.yayinDurumu(not.id, yayinda: yayinda);
        KampusToast.basari(
          yayinda ? 'Not yeniden yayında' : 'Not yayından kaldırıldı',
          mesaj: ulasti ? null : _yavas,
        );
      } catch (e) {
        if (mounted) {
          KampusToast.hata(
            'Değiştirilemedi',
            mesaj: DostcaHata.metin(e),
            context: context,
          );
        }
      }
    });
  }

  Future<void> _sil(DersNotu not) async {
    if (not.satisSayisi > 0) {
      if (!not.yayinda) {
        KampusToast.bilgi(
          'Bu not silinemez',
          mesaj:
              '${not.satisSayisi} öğrenci bu notu aldı ve erişimi sürüyor. '
              'Not zaten yayında değil; başka kimse göremez.',
          context: context,
        );
        return;
      }
      final kaldir = await notOnayi(
        context,
        baslik: 'Bu not silinemez',
        mesaj:
            '${not.satisSayisi} öğrenci bu notu aldı; silinirse erişimlerini kaybederler. '
            'Bunun yerine yayından kaldırabilirsin.',
        onay: 'Yayından kaldır',
        ikon: Icons.lock_person_rounded,
      );
      if (kaldir && mounted) await _yayin(not, yayinda: false, sorma: true);
      return;
    }
    final evet = await notOnayi(
      context,
      baslik: 'Notu sil?',
      mesaj:
          'Not, dosyaları, beğenileri ve talepleriyle birlikte kalıcı olarak silinir. '
          'Bu işlem geri alınamaz.',
      onay: 'Sil',
      tehlikeli: true,
      ikon: Icons.delete_forever_rounded,
    );
    if (!evet || !mounted) return;
    await _mesgulIken(() async {
      try {
        final ulasti = await _servis.sil(not);
        KampusToast.basari('Not silindi', mesaj: ulasti ? null : _yavas);
        if (mounted) Navigator.pop(context);
      } catch (e) {
        if (mounted) {
          KampusToast.hata(
            'Silinemedi',
            mesaj: DostcaHata.metin(e),
            context: context,
          );
        }
      }
    });
  }

  void _sohbet(DersNotu not, TalepDurumu durum) {
    if (!_girisVar()) return;
    Navigator.push(context, _sohbetSayfasi(not, durum));
  }

  /// Sohbeti notla ilgili hazır bir cümleyle açar. Mesaj gönderilmez, yazma
  /// alanına konur; kişi dilediği gibi değiştirir.
  static Route<void> _sohbetSayfasi(DersNotu not, TalepDurumu durum) {
    final ad = not.baslik.trim().isEmpty
        ? 'Notun'
        : '"${not.baslik.trim()}" notun';
    final taslak = switch (durum) {
      TalepDurumu.bekliyor =>
        'Merhaba, $ad için talep gönderdim. Ödemeyi nasıl yapalım?',
      TalepDurumu.reddedildi =>
        'Merhaba, $ad için talebim onaylanmamış. Bir yanlışlık olabilir mi?',
      _ => null,
    };
    final ilkKez =
        taslak != null && _taslakVerilenler.add('${not.id}/${durum.name}');
    return MaterialPageRoute(
      builder: (_) => ChatScreen(
        hedefUserId: not.userId,
        teklifMesaj: ilkKez ? taslak : null,
      ),
    );
  }

  void _talepler(DersNotu not) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => NotTalepleriEkrani(notId: not.id, ilk: not),
    ),
  );

  void _duzenle(DersNotu not) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => NotDuzenleEkrani(not: not)),
  );

  Future<void> _paylas(DersNotu not) async {
    final etiket = not.satilik ? NotBicim.fiyat(not.fiyat) : 'ücretsiz';
    // iPad'de paylaşım penceresi ekrandaki bir yere bağlanmak zorunda.
    final ekran = MediaQuery.sizeOf(context);
    try {
      await SharePlus.instance.share(
        ShareParams(
          subject: not.baslik,
          text:
              '${not.baslik} ($etiket)\n'
              'Erzurum Kampüs\'te bu ders notuna göz at: $_paylasimAdresi${not.id}',
          sharePositionOrigin: Rect.fromLTWH(ekran.width - 120, 40, 44, 44),
        ),
      );
    } catch (e) {
      debugPrint('Paylaşılamadı: $e');
      if (!mounted) return;
      KampusToast.hata(
        'Paylaşım açılamadı',
        mesaj: '"Bağlantıyı kopyala" ile alıp kendin de gönderebilirsin.',
        context: context,
      );
    }
  }

  void _secenekler(DersNotu not, TalepDurumu durum) {
    final benim = not.sahibi(_uid);
    notSayfasiAc<void>(
      context,
      baslik: not.baslik.isEmpty ? 'Not' : not.baslik,
      icerik: (c) {
        Widget satir(
          IconData ikon,
          String metin,
          VoidCallback onTap, {
          bool tehlikeli = false,
        }) {
          final renk = tehlikeli ? c.kcHata : c.kcText;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(ikon, color: tehlikeli ? c.kcHata : c.kcSub),
            title: Text(
              metin,
              style: TextStyle(color: renk, fontWeight: FontWeight.w600),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onTap: () {
              Navigator.pop(c);
              onTap();
            },
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (benim) ...[
              satir(Icons.edit_rounded, 'Düzenle', () => _duzenle(not)),
              if (not.yayinda)
                satir(
                  Icons.visibility_off_rounded,
                  'Yayından kaldır',
                  () => _yayin(not, yayinda: false),
                )
              else
                satir(
                  Icons.publish_rounded,
                  'Yayına al',
                  () => _yayin(not, yayinda: true),
                ),
              satir(
                Icons.delete_outline_rounded,
                'Sil',
                () => _sil(not),
                tehlikeli: true,
              ),
            ] else ...[
              satir(
                Icons.person_rounded,
                'Paylaşanın profili',
                () => _profil(not.userId),
              ),
              if (durum == TalepDurumu.onaylandi)
                satir(
                  Icons.report_problem_rounded,
                  'Sorun bildir',
                  () => _sorunBildir(not),
                ),
              satir(
                Icons.flag_rounded,
                'Şikâyet et',
                () => _sikayetEt(not, durum),
                tehlikeli: true,
              ),
            ],
            satir(Icons.link_rounded, 'Bağlantıyı kopyala', () {
              Clipboard.setData(
                ClipboardData(text: '$_paylasimAdresi${not.id}'),
              );
              KampusToast.basari('Bağlantı kopyalandı', context: context);
            }),
          ],
        );
      },
    );
  }

  void _profil(String uid) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ProfileScreen(userId: uid)),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Parçalar
// ─────────────────────────────────────────────────────────────────────────────

/// Not gelmeden önce ya da gösterilemediğinde: geri düğmeli sade sayfa.
class _BosSayfa extends StatelessWidget {
  const _BosSayfa({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.kcBg,
    appBar: AppBar(
      backgroundColor: context.kcBg,
      surfaceTintColor: Colors.transparent,
    ),
    body: Center(
      child: Padding(padding: const EdgeInsets.only(bottom: 56), child: child),
    ),
  );
}

class _CamDugme extends StatelessWidget {
  const _CamDugme({
    this.ikon,
    this.ipucu,
    this.onTap,
    this.renk,
    this.geri = false,
  });
  final IconData? ikon;
  final String? ipucu;
  final VoidCallback? onTap;
  final Color? renk;
  final bool geri;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: IconButton(
        tooltip: geri ? 'Geri' : ipucu,
        onPressed: geri ? () => Navigator.maybePop(context) : onTap,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white.withValues(alpha: 0.14),
          minimumSize: const Size(40, 40),
        ),
        icon: Icon(
          geri ? Icons.arrow_back_rounded : ikon,
          color: renk ?? Colors.white,
          size: 21,
        ),
      ),
    );
  }
}

/// Üst bölüm: önizleme sayfaları kâğıt gibi yan yana; kilitliler en sonda.
class _Galeri extends StatefulWidget {
  const _Galeri({required this.not, required this.erisim});
  final DersNotu not;
  final bool erisim;

  @override
  State<_Galeri> createState() => _GaleriState();
}

class _GaleriState extends State<_Galeri> {
  // keepPage: false — dıştaki kaydırmanın PageStorage kaydını sayfa sanmasın.
  final _sayfalar = PageController(viewportFraction: 0.6, keepPage: false);
  int _aktif = 0;

  @override
  void dispose() {
    _sayfalar.dispose();
    super.dispose();
  }

  List<String> get _gorseller {
    final n = widget.not;
    final kapak = n.kapakResmiUrl;
    return [
      if (kapak != null && kapak.isNotEmpty) kapak,
      ...n.onizlemeler.where((u) => u != kapak),
    ];
  }

  /// Satın alınmamış satılık notun kilitli sayfa sayısı (bilinmiyorsa -1).
  int get _kilitli {
    final n = widget.not;
    if (!n.satilik || widget.erisim) return 0;
    if (n.fotografli) return n.kilitliResimSayisi;
    final kalan = n.sayfaSayisi - n.previewResimler.length;
    return n.sayfaSayisi > 0 ? (kalan > 0 ? kalan : 0) : -1;
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.not;
    final gorseller = _gorseller;
    final kilitli = _kilitli;
    final kilitKarti = kilitli != 0;
    final toplam = gorseller.isEmpty
        ? 1
        : gorseller.length + (kilitKarti ? 1 : 0);
    final ust = MediaQuery.paddingOf(context).top + kToolbarHeight;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1E1B4B), Color(0xFF312E81), Color(0xFF4338CA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.only(top: ust, bottom: 14),
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _sayfalar,
                itemCount: toplam,
                onPageChanged: (i) => setState(() => _aktif = i),
                itemBuilder: (_, i) {
                  Widget icerik;
                  if (gorseller.isEmpty) {
                    icerik = Hero(
                      tag: 'not-kapak-${n.id}',
                      child: UretilenKapak(
                        anahtar: n.ders.isNotEmpty ? n.ders : n.baslik,
                        tur: n.tur,
                      ),
                    );
                  } else if (i >= gorseller.length) {
                    icerik = _KilitKarti(sayi: kilitli, arka: gorseller.last);
                  } else {
                    final resim = CachedNetworkImage(
                      imageUrl: gorseller[i],
                      fit: BoxFit.cover,
                      memCacheWidth: 900,
                      fadeInDuration: const Duration(milliseconds: 180),
                      placeholder: (_, _) => ColoredBox(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                      errorWidget: (_, _, _) => ColoredBox(
                        color: Colors.white.withValues(alpha: 0.08),
                        child: const Icon(
                          Icons.broken_image_rounded,
                          color: Colors.white54,
                        ),
                      ),
                    );
                    icerik = GestureDetector(
                      onTap: () => NotGoruntuleyici.ac(
                        context,
                        resimler: gorseller,
                        baslangic: i,
                        baslik: n.baslik,
                        kilitliSayisi: kilitli > 0 ? kilitli : 0,
                      ),
                      child: i == 0
                          ? Hero(tag: 'not-kapak-${n.id}', child: resim)
                          : resim,
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 3 / 4,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 22,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: icerik,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            if (toplam > 1)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _aktif >= gorseller.length
                      ? 'Kilitli sayfalar'
                      : '${n.satilik && !widget.erisim ? 'Önizleme' : 'Sayfa'} ${_aktif + 1} / ${gorseller.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              )
            else
              const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _KilitKarti extends StatelessWidget {
  const _KilitKarti({required this.sayi, required this.arka});
  final int sayi;
  final String arka;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: _bulanik,
          child: CachedNetworkImage(
            imageUrl: arka,
            fit: BoxFit.cover,
            memCacheWidth: 300,
          ),
        ),
        ColoredBox(color: const Color(0xFF1E1B4B).withValues(alpha: 0.72)),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.lock_rounded, color: Colors.white, size: 34),
              const SizedBox(height: 10),
              Text(
                sayi > 0 ? '+$sayi sayfa' : 'Notun tamamı',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Satın alınca açılır',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static final _bulanik = ImageFilter.blur(sigmaX: 14, sigmaY: 14);
}

class _Baslik extends StatelessWidget {
  const _Baslik({required this.not});
  final DersNotu not;

  @override
  Widget build(BuildContext context) {
    final n = not;
    final sayfa = n.fotografli ? n.fotografSayisi : n.sayfaSayisi;
    final alt = [
      n.ders,
      n.bolum,
      n.universite,
    ].where((s) => s.trim().isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            NotFiyatRozeti(not: n, buyuk: true),
            NotRozeti(
              metin: sayfa > 0
                  ? '${n.tur.etiket} · $sayfa sayfa'
                  : n.tur.etiket,
              ikon: n.fotografli
                  ? Icons.photo_library_rounded
                  : Icons.picture_as_pdf_rounded,
              renk: context.kcSub,
              zemin: context.kcSurf2,
              buyuk: true,
            ),
            if (n.donem.isNotEmpty)
              NotRozeti(
                metin: n.donem,
                ikon: Icons.event_note_rounded,
                renk: context.kcSub,
                zemin: context.kcSurf2,
                buyuk: true,
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          n.baslik.isEmpty ? 'Başlıksız not' : n.baslik,
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            height: 1.22,
            color: context.kcText,
          ),
        ),
        if (alt.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            alt,
            style: TextStyle(fontSize: 14, height: 1.45, color: context.kcSub),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          'Paylaşıldı: ${NotBicim.zaman(n.timestamp)}',
          style: TextStyle(fontSize: 12.5, color: context.kcMuted),
        ),
      ],
    );
  }
}

class _Sayilar extends StatelessWidget {
  const _Sayilar({required this.not});
  final DersNotu not;

  @override
  Widget build(BuildContext context) {
    final n = not;
    Widget hucre(Widget ust, String alt) => Expanded(
      child: Column(
        children: [
          ust,
          const SizedBox(height: 3),
          Text(
            alt,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: context.kcSub),
          ),
        ],
      ),
    );
    TextStyle sayi() => TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w800,
      color: context.kcText,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget ayrac() => Container(
      width: 1,
      height: 30,
      color: context.kcBord.withValues(alpha: 0.6),
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          // Ücretsiz notlar puanlanmaz.
          if (n.satilik || n.degerlendirmeSayisi > 0) ...[
            hucre(
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.star_rounded,
                    size: 18,
                    color: NotRenkleri.yildiz,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    n.degerlendirmeSayisi > 0
                        ? NotBicim.puan(n.degerlendirmeOrt)
                        : '–',
                    style: sayi(),
                  ),
                ],
              ),
              n.degerlendirmeSayisi > 0
                  ? '${n.degerlendirmeSayisi} değerlendirme'
                  : 'Henüz puan yok',
            ),
            ayrac(),
          ],
          hucre(Text(NotBicim.sayi(n.begeniSayisi), style: sayi()), 'beğeni'),
          ayrac(),
          n.satilik
              ? hucre(
                  Text(NotBicim.sayi(n.satisSayisi), style: sayi()),
                  'kişi aldı',
                )
              : hucre(
                  Text(NotBicim.sayi(n.indirmeSayisi), style: sayi()),
                  'kez açıldı',
                ),
        ],
      ),
    );
  }
}

class _AcilirMetin extends StatefulWidget {
  const _AcilirMetin(this.metin);
  final String metin;

  @override
  State<_AcilirMetin> createState() => _AcilirMetinState();
}

class _AcilirMetinState extends State<_AcilirMetin> {
  bool _acik = false;

  @override
  Widget build(BuildContext context) {
    final uzun =
        widget.metin.length > 260 || '\n'.allMatches(widget.metin).length > 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Text(
            widget.metin,
            maxLines: _acik || !uzun ? null : 5,
            overflow: _acik || !uzun
                ? TextOverflow.visible
                : TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              height: 1.6,
              color: context.kcText.withValues(alpha: 0.85),
            ),
          ),
        ),
        if (uzun)
          TextButton(
            onPressed: () => setState(() => _acik = !_acik),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 40),
              foregroundColor: context.kcVurgu,
            ),
            child: Text(
              _acik ? 'Daha az göster' : 'Devamını oku',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }
}

class _Etiket extends StatelessWidget {
  const _Etiket(this.metin);
  final String metin;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: context.kcVurguZemin,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      '#$metin',
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: context.kcVurgu,
      ),
    ),
  );
}

/// "Bu notta": içerik özeti ve satın alınca neyin açılacağı.
class _BuNotta extends StatelessWidget {
  const _BuNotta({required this.not, required this.erisim});
  final DersNotu not;
  final bool erisim;

  @override
  Widget build(BuildContext context) {
    final n = not;
    final satirlar = <(IconData, String)>[];
    if (n.fotografli) {
      satirlar.add((
        Icons.photo_library_rounded,
        '${n.fotografSayisi} sayfa fotoğraf',
      ));
      if (n.satilik && !erisim) {
        satirlar.add((
          Icons.visibility_rounded,
          '${n.resimler.length} sayfa önizlemede açık, ${n.kilitliResimSayisi} sayfa kilitli',
        ));
      }
    } else {
      satirlar.add((
        Icons.picture_as_pdf_rounded,
        n.sayfaSayisi > 0 ? '${n.sayfaSayisi} sayfalık PDF' : 'PDF belgesi',
      ));
      if (n.satilik && !erisim && n.previewResimler.isNotEmpty) {
        satirlar.add((
          Icons.visibility_rounded,
          '${n.previewResimler.length} önizleme görseli',
        ));
      }
    }
    if (n.satilik && !erisim) {
      satirlar.add((
        Icons.lock_open_rounded,
        'Satın alınca notun tamamı açılır ve Notlarım\'a eklenir',
      ));
    } else if (n.ucretsiz) {
      satirlar.add((Icons.lock_open_rounded, 'Herkese açık, ücretsiz'));
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bu notta',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: context.kcText,
            ),
          ),
          const SizedBox(height: 10),
          for (final (ikon, metin) in satirlar)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(ikon, size: 18, color: context.kcVurgu),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      metin,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: context.kcText,
                      ),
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

class _SaticiKarti extends StatefulWidget {
  const _SaticiKarti({required this.not});
  final DersNotu not;

  @override
  State<_SaticiKarti> createState() => _SaticiKartiState();
}

class _SaticiKartiState extends State<_SaticiKarti> {
  late final Stream<SaticiOzeti> _akis = NotServisi.instance.saticiyiDinle(
    widget.not.userId,
  );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SaticiOzeti>(
      stream: _akis,
      builder: (context, s) {
        final o = s.data;
        final ad = (o?.ad.isNotEmpty ?? false)
            ? o!.ad
            : (widget.not.userAd.isEmpty
                  ? 'Kampüs öğrencisi'
                  : widget.not.userAd);
        final foto = (o?.foto.isNotEmpty ?? false)
            ? o!.foto
            : widget.not.userPhotoUrl;
        final silinmis = o?.silinmis ?? false;

        return Material(
          color: context.kcSurf,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: silinmis
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProfileScreen(userId: widget.not.userId),
                    ),
                  ),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: context.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : AppColors.border,
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      KisiAvatari(
                        ad: silinmis ? null : ad,
                        url: silinmis ? null : foto,
                        boyut: 46,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              silinmis ? 'Silinmiş hesap' : ad,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: context.kcText,
                              ),
                            ),
                            const SizedBox(height: 3),
                            if (o != null && o.puanSayisi > 0)
                              Row(
                                children: [
                                  NotYildizlari(puan: o.puan, boyut: 14),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      '${NotBicim.puan(o.puan)} · ${o.puanSayisi} değerlendirme',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: context.kcSub,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              Text(
                                widget.not.satilik
                                    ? 'Satıcı olarak henüz değerlendirilmedi'
                                    : 'Profiline git',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: context.kcSub,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (!silinmis)
                        Icon(
                          Icons.chevron_right_rounded,
                          color: context.kcMuted,
                        ),
                    ],
                  ),
                  if (o?.uyariVar ?? false) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.kcHataZemin,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 18,
                            color: context.kcHata,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Bu satıcı hakkında farklı alıcılardan sorun bildirimleri var.',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.35,
                                color: context.kcHata,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Degerlendirmeler extends StatefulWidget {
  const _Degerlendirmeler({required this.not, required this.benimki});
  final DersNotu not;
  final NotDegerlendirmesi? benimki;

  @override
  State<_Degerlendirmeler> createState() => _DegerlendirmelerState();
}

class _DegerlendirmelerState extends State<_Degerlendirmeler> {
  late Stream<List<NotDegerlendirmesi>> _akis = _yeniAkis();

  Stream<List<NotDegerlendirmesi>> _yeniAkis() =>
      NotServisi.instance.degerlendirmeleriDinle(widget.not.id);

  @override
  Widget build(BuildContext context) {
    final n = widget.not;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NotBolumBasligi(
          'Değerlendirmeler',
          sag: n.degerlendirmeSayisi > 0
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NotYildizlari(puan: n.degerlendirmeOrt, boyut: 15),
                    const SizedBox(width: 6),
                    Text(
                      '${NotBicim.puan(n.degerlendirmeOrt)} (${n.degerlendirmeSayisi})',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.kcSub,
                      ),
                    ),
                  ],
                )
              : null,
        ),
        StreamBuilder<List<NotDegerlendirmesi>>(
          stream: _akis,
          builder: (context, s) {
            final liste = s.data ?? const <NotDegerlendirmesi>[];
            if (liste.isEmpty) {
              if (n.degerlendirmeSayisi > 0) {
                if (s.hasError) {
                  return KampusDurum.hata(
                    hata: s.error,
                    baslik: 'Değerlendirmeler yüklenemedi',
                    tekrar: () => setState(() => _akis = _yeniAkis()),
                    yogun: true,
                  );
                }
                if (!s.hasData) {
                  return const IskeletNabzi(
                    child: IskeletKutu(
                      en: double.infinity,
                      boy: 92,
                      yaricap: 14,
                    ),
                  );
                }
              }
              return Text(
                'Henüz değerlendirme yok. Notu alanlar puan verebilir.',
                style: TextStyle(
                  fontSize: 14,
                  color: context.kcSub,
                  height: 1.5,
                ),
              );
            }
            return Column(
              children: [
                for (final d in liste)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: context.kcSurf,
                        borderRadius: BorderRadius.circular(14),
                        border: d.aliciUid == widget.benimki?.aliciUid
                            ? Border.all(
                                color: AppColors.accent.withValues(alpha: 0.4),
                              )
                            : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              KisiAvatari(ad: d.ad, url: d.foto, boyut: 30),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  d.aliciUid == widget.benimki?.aliciUid
                                      ? 'Senin değerlendirmen'
                                      : (d.ad.isEmpty
                                            ? 'Kampüs öğrencisi'
                                            : d.ad),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: context.kcText,
                                  ),
                                ),
                              ),
                              NotYildizlari(
                                puan: d.yildiz.toDouble(),
                                boyut: 14,
                              ),
                            ],
                          ),
                          if (d.yorum.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              d.yorum,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.5,
                                color: context.kcText,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            NotBicim.zaman(d.zaman),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.kcMuted,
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
      ],
    );
  }
}

class _EylemCubugu extends StatelessWidget {
  const _EylemCubugu({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.kcSurf,
        border: Border(
          top: BorderSide(color: context.kcBord.withValues(alpha: 0.5)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(children: children),
        ),
      ),
    );
  }
}

class _FiyatKutusu extends StatelessWidget {
  const _FiyatKutusu({required this.fiyat});
  final double? fiyat;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 4),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Fiyat', style: TextStyle(fontSize: 12, color: context.kcSub)),
        Text(
          NotBicim.fiyat(fiyat),
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: context.kcText,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

// ── Formlar (alt sayfalar) ─────────────────────────────────────────────────

class _AdimSatiri extends StatelessWidget {
  const _AdimSatiri(this.no, this.baslik, this.metin);
  final int no;
  final String baslik;
  final String metin;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.kcVurguZemin,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$no',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: context.kcVurgu,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                baslik,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: context.kcText,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                metin,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: context.kcSub,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Talep formu: onaylanırsa satıcıya iletilecek mesajı döner ('' olabilir).
class _TalepFormu extends StatefulWidget {
  const _TalepFormu();

  @override
  State<_TalepFormu> createState() => _TalepFormuState();
}

class _TalepFormuState extends State<_TalepFormu> {
  final _mesaj = TextEditingController();

  @override
  void dispose() {
    _mesaj.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _AdimSatiri(1, 'Talebini gönder', 'Satıcıya bildirim gider.'),
        const _AdimSatiri(
          2,
          'Mesajlaş, ödemeyi ayarla',
          'Ödeme uygulama dışında, satıcıyla aranızda yapılır.',
        ),
        const _AdimSatiri(
          3,
          'Not sana açılır',
          'Satıcı onaylayınca not Notlarım\'a eklenir, hep seninle kalır.',
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _mesaj,
          maxLength: 300,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: notAlanSusu(
            context,
            etiket: 'Satıcıya mesajın (isteğe bağlı)',
            ipucu: 'Örn. Yarın kampüste elden ödeyebilirim.',
          ),
        ),
        const SizedBox(height: 8),
        NotButonu(
          etiket: 'Talebi gönder',
          ikon: Icons.send_rounded,
          onPressed: () => Navigator.pop(context, _mesaj.text),
        ),
      ],
    );
  }
}

/// Yıldız + yorum. (yıldız, yorum) döner.
class _DegerlendirmeFormu extends StatefulWidget {
  const _DegerlendirmeFormu();

  @override
  State<_DegerlendirmeFormu> createState() => _DegerlendirmeFormuState();
}

class _DegerlendirmeFormuState extends State<_DegerlendirmeFormu> {
  final _yorum = TextEditingController();
  int _yildiz = 0;

  static const _anlamlar = [
    '',
    'Hiç beğenmedim',
    'Beklediğim gibi değil',
    'İdare eder',
    'İyi',
    'Harika',
  ];

  @override
  void dispose() {
    _yorum.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (i) {
            final dolu = i < _yildiz;
            return IconButton(
              tooltip: '${i + 1} yıldız',
              iconSize: 40,
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() => _yildiz = i + 1);
              },
              icon: AnimatedScale(
                scale: dolu ? 1.08 : 1,
                duration: const Duration(milliseconds: 140),
                child: Icon(
                  dolu ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: dolu ? NotRenkleri.yildiz : context.kcMuted,
                ),
              ),
            );
          }),
        ),
        // Yıldız seçilmeden önce de yeri dursun ki pencere zıplamasın.
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(22),
          child: Center(
            child: Text(
              _anlamlar[_yildiz],
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: context.kcSub,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _yorum,
          maxLength: 500,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: notAlanSusu(
            context,
            etiket: 'Yorumun (isteğe bağlı)',
            ipucu: 'Not işine yaradı mı? Neler vardı?',
          ),
        ),
        const SizedBox(height: 8),
        NotButonu(
          etiket: 'Gönder',
          onPressed: _yildiz == 0
              ? null
              : () => Navigator.pop(context, (_yildiz, _yorum.text)),
        ),
      ],
    );
  }
}

/// Sebep seç + açıklama. (sebep, açıklama) döner.
class _SebepFormu extends StatefulWidget {
  const _SebepFormu({required this.sebepler, required this.dugme});
  final List<String> sebepler;
  final String dugme;

  @override
  State<_SebepFormu> createState() => _SebepFormuState();
}

class _SebepFormuState extends State<_SebepFormu> {
  final _aciklama = TextEditingController();
  String? _secili;

  @override
  void dispose() {
    _aciklama.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioGroup<String>(
          groupValue: _secili,
          onChanged: (v) => setState(() => _secili = v),
          child: Column(
            children: [
              for (final s in widget.sebepler)
                RadioListTile<String>(
                  value: s,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: AppColors.accent,
                  title: Text(
                    s,
                    style: TextStyle(fontSize: 14.5, color: context.kcText),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _aciklama,
          maxLength: 500,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: notAlanSusu(
            context,
            etiket: 'Açıklama (isteğe bağlı)',
            ipucu: 'Ne oldu? Kısaca anlat.',
          ),
        ),
        const SizedBox(height: 8),
        NotButonu(
          etiket: widget.dugme,
          renk: const Color(0xFFDC2626),
          onPressed: _secili == null
              ? null
              : () => Navigator.pop(context, (_secili!, _aciklama.text)),
        ),
      ],
    );
  }
}
