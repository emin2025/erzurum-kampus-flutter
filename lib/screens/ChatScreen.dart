import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/dostca_hata.dart';
import '../core/yonetici.dart';
import '../core/zaman.dart';
import '../services/aktif_sohbet.dart';
import '../services/engelleme_servisi.dart';
import '../services/sohbet_fotograflari.dart';
import '../services/sohbet_kisileri.dart';
import '../services/sohbet_mesajlari.dart';
import '../services/sohbet_servisi.dart';
import '../services/sohbet_taslaklari.dart';
import '../services/sohbet_temizleyici.dart';
import '../services/yaziyor_gostergesi.dart';
import '../theme/app_colors.dart';
import '../widgets/durum_gorunumleri.dart';
import '../widgets/engelleme_akisi.dart';
import '../widgets/fotograf_secici.dart';
import '../widgets/kampus_bildirim.dart';
import '../widgets/kampus_onay.dart';
import '../widgets/kisi_avatari.dart';
import '../widgets/kullanici_sikayeti.dart';
import 'ImageDetailScreen.dart';
import 'PostDetailScreenState.dart';
import 'ProfileScreen.dart';
import 'sohbet/mesaj_balonu.dart';
import 'sohbet/mesaj_secenekleri.dart';
import 'sohbet/sohbet_girisi.dart';
import 'sohbet/sohbet_modeli.dart';
import 'sohbet/sohbet_parcalari.dart';
import 'sohbet/sohbet_renkleri.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Sohbet ekranı
//
//  Görünüm parçaları lib/screens/sohbet/ altında, yazma işlemleri
//  SohbetServisi'nde; burada yalnızca ekranın akışı durur.
// ─────────────────────────────────────────────────────────────────────────────

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.hedefUserId,
    this.kategori,
    this.teklifMesaj,
    this.teklifPostId,
    this.teklifPostBaslik,
    this.teklifPostResim,
    this.teklifPostFiyat,
    this.teklifPostTuru,
    this.db,
    this.benimUid,
  });

  final String hedefUserId;
  final String? kategori;

  /// Yazma alanına hazır konan metin; kullanıcı göndermeden gitmez.
  final String? teklifMesaj;
  final String? teklifPostId;
  final String? teklifPostBaslik;
  final String? teklifPostResim;
  final String? teklifPostFiyat;

  /// İlanın paylaşım türü; sohbetteki ilan kartının rozetini belirler.
  final String? teklifPostTuru;

  /// Yalnızca testlerde verilir.
  @visibleForTesting
  final FirebaseFirestore? db;
  @visibleForTesting
  final String? benimUid;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  late final FirebaseFirestore _db = widget.db ?? FirebaseFirestore.instance;
  late final String _benim;
  late final SohbetServisi _servis;
  late final SohbetMesajlari _mesajlar;
  late final SohbetFotograflari _fotograflar;
  late final YaziyorYazici _yazici;
  late final YaziyorOkuyucu _karsiYaziyor;

  /// Oturum yoksa ekran hiç kurulmaz; kapanırken de hiçbir şeye dokunulmaz.
  bool _hazir = false;

  final _metin = TextEditingController();
  final _odak = FocusNode();
  final _kaydirma = ScrollController();

  // Yalnızca ilgili küçük parça yenilensin diye ayrı tutulanlar.
  final _gonderilebilir = ValueNotifier(false);
  final _cevrimici = ValueNotifier(false);
  final _asagiDugmesi = ValueNotifier(false);
  final _yeniGelen = ValueNotifier(0);

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _hedefAboneligi;
  StreamSubscription<bool>? _engelledimAboneligi;
  StreamSubscription<bool>? _engellendimAboneligi;

  KisiBilgisi? _hedef;
  bool _fotoArandi = false;
  bool _engelledim = false;
  bool _engellendim = false;

  YanitBilgisi? _yanit;

  /// İlandan gelindiyse mesaja eklenecek kart.
  bool _ilanEkli = false;
  bool _ilanKarariVerildi = false;

  // ── Liste ──────────────────────────────────────────────────────────────────
  //  Liste ters durur ve bir "çapa"dan iki yana büyür: çapadan yeniler alta,
  //  eskiler üste eklenir. Böylece yukarıda eski mesajları okurken yeni mesaj
  //  gelince ekran yerinden oynamaz.
  static const _merkez = ValueKey('eskiler');
  List<SohbetMesaji> _gorunen = const [];
  int _capa = 0;

  /// Sunucudan ilk liste geldi; bundan sonra gelenler gerçekten yeni mesaj.
  bool _oturdu = false;
  int _kendiligindenYukleme = 0;

  final Set<String> _gorulduYazilan = {};
  bool _sayfaUstte = false;
  Timer? _gizlenme;

  // ═══════════════════════════════════════════════════════════════════════════
  //  KURULUŞ
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  void initState() {
    super.initState();
    _benim = widget.benimUid ?? FirebaseAuth.instance.currentUser?.uid ?? '';
    final hedef = widget.hedefUserId;
    if (_benim.isEmpty || hedef.isEmpty || hedef == _benim) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.maybePop(context);
      });
      return;
    }
    _hazir = true;
    _servis = SohbetServisi(benim: _benim, diger: hedef, db: _db);
    _hedef = SohbetKisileri.hazir(hedef);

    _mesajlar = SohbetMesajlari(_servis.mesajlar)
      ..addListener(_mesajlarDegisti)
      ..baslat();
    _fotograflar = SohbetFotograflari.sohbet(_servis)
      ..addListener(_fotograflarDegisti);
    _yazici = YaziyorYazici(_servis.yaziyorKaydi(_benim));
    _karsiYaziyor = YaziyorOkuyucu(_servis.yaziyorKaydi(hedef));
    _hedefiDinle();
    _engelleriDinle();

    _metin.text = switch (widget.teklifMesaj) {
      final String m when m.isNotEmpty => m,
      _ => SohbetTaslaklari.al(hedef) ?? '',
    };
    _sonMetin = _metin.text;
    _metin.addListener(_metinDegisti);
    _gonderilebilirligiYenile();

    _kaydirma.addListener(_kaydirildi);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hazir) return;
    final ustte = ModalRoute.isCurrentOf(context) ?? true;
    if (ustte == _sayfaUstte) return;
    _sayfaUstte = ustte;
    _gizlenme?.cancel();
    if (ustte) {
      AktifSohbet.goster(
        this,
        uid: _benim,
        sohbetId: _servis.sohbetId,
        db: _db,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => _gorulduIsaretle());
    } else {
      // Kısa pencereler (seçenekler, onay) sohbetten çıkmak sayılmaz.
      _gizlenme = Timer(
        const Duration(seconds: 3),
        () => AktifSohbet.gizle(this),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState durum) {
    if (!_hazir) return;
    if (durum == AppLifecycleState.resumed) {
      _gorulduIsaretle();
    } else {
      _yazici.durdu();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hedefAboneligi?.cancel();
    _engelledimAboneligi?.cancel();
    _engellendimAboneligi?.cancel();
    _gizlenme?.cancel();
    if (_hazir) {
      AktifSohbet.gizle(this);
      _yazici.durdu();
      _karsiYaziyor.dispose();
      SohbetTaslaklari.koy(
        widget.hedefUserId,
        _metin.text == widget.teklifMesaj ? '' : _metin.text,
      );
      // Eski sürümler listedeki satırı mesajdan biraz sonra yazar; sohbet
      // açıkken okunan mesaj listede "okunmamış" kalmasın.
      if (_gorulduYazilan.isNotEmpty && _hepsiOkundu) {
        _servis.satiriOkunduYap();
      }
      _mesajlar
        ..removeListener(_mesajlarDegisti)
        ..dispose();
      _fotograflar.removeListener(_fotograflarDegisti);
    }
    _metin.dispose();
    _odak.dispose();
    _kaydirma.dispose();
    _gonderilebilir.dispose();
    _cevrimici.dispose();
    _asagiDugmesi.dispose();
    _yeniGelen.dispose();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  KARŞI TARAF
  // ═══════════════════════════════════════════════════════════════════════════

  bool get _yoneticiyle => Yonetici.mi(widget.hedefUserId);
  bool get _hesapKapali => _hedef?.silinmis ?? false;

  /// Mesaj yazılamıyor mu? (engel ya da kapatılmış hesap)
  bool get _girisKapali => _hesapKapali || _engelledim || _engellendim;

  String get _ad => _hedef?.ad ?? '';

  /// Kişinin belgesi tek dinleyiciyle izlenir: ad, fotoğraf, çevrimiçi.
  void _hedefiDinle() {
    _hedefAboneligi = _db
        .collection('users')
        .doc(widget.hedefUserId)
        .snapshots()
        .listen((belge) {
          final veri = belge.data();
          if (veri == null) {
            // Önbellekten gelen "yok" cevabı yanıltıcı olabilir; sunucu da
            // yok diyorsa hesap kapatılmıştır.
            if (belge.metadata.isFromCache) return;
            _cevrimici.value = false;
            _hedefiYaz(KisiBilgisi.kapali);
            return;
          }
          _cevrimici.value = _suAnBurada(veri);
          var kisi = KisiBilgisi.belgeden(veri);
          if (kisi.foto == null) {
            kisi = kisi.fotografla(_hedef?.foto);
            if (kisi.foto == null && !_fotoArandi) {
              _fotoArandi = true;
              unawaited(_fotografiAra(kisi));
            }
          }
          _hedefiYaz(kisi);
        }, onError: (Object e) => debugPrint('Kişi dinlenemedi: $e'));
  }

  void _hedefiYaz(KisiBilgisi kisi) {
    SohbetKisileri.guncelle(widget.hedefUserId, kisi);
    if (!mounted || kisi == _hedef) return;
    setState(() => _hedef = kisi);
  }

  /// Uygulama çökerse "çevrimiçi" bilgisi kapanamadan kalır; uzun süredir
  /// yenilenmeyen bilgiye güvenilmez.
  static bool _suAnBurada(Map<String, dynamic> veri) {
    if (veri['isOnline'] != true) return false;
    final son = veri['lastSeen'];
    return son is! Timestamp ||
        DateTime.now().difference(son.toDate()) < const Duration(hours: 12);
  }

  /// Fotoğraf adresi belgeye yazılmamış eski hesaplar için tek seferlik arama.
  Future<void> _fotografiAra(KisiBilgisi kisi) async => _hedefiYaz(
    await SohbetKisileri.fotografiTamamla(widget.hedefUserId, kisi),
  );

  void _engelleriDinle() {
    void hata(Object e) => debugPrint('Engel bilgisi okunamadı: $e');
    _engelledimAboneligi =
        EngellemeServisi.engelliMi(
          benim: _benim,
          hedef: widget.hedefUserId,
          db: _db,
        ).listen((v) {
          if (mounted && v != _engelledim) setState(() => _engelledim = v);
        }, onError: hata);
    _engellendimAboneligi =
        EngellemeServisi.engelliMi(
          benim: widget.hedefUserId,
          hedef: _benim,
          db: _db,
        ).listen((v) {
          if (mounted && v != _engellendim) setState(() => _engellendim = v);
        }, onError: hata);
  }

  void _git(Widget sayfa) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => sayfa));

  void _profilAc() {
    if (_hesapKapali) {
      KampusToast.bilgi(
        'Bu hesap kapatılmış',
        mesaj: 'Profili artık görüntülenemiyor; eski mesajlar burada kalır.',
        ikon: Icons.person_off_outlined,
      );
      return;
    }
    _git(ProfileScreen(userId: widget.hedefUserId, sohbettenAcildi: true));
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  MESAJ LİSTESİ
  // ═══════════════════════════════════════════════════════════════════════════

  double get _alttanUzaklik {
    if (!_kaydirma.hasClients) return 0;
    final p = _kaydirma.position;
    return p.hasContentDimensions ? p.pixels - p.minScrollExtent : 0;
  }

  bool get _altta => _alttanUzaklik < 120;

  void _mesajlarDegisti() {
    if (!mounted) return;
    final tumu = [for (final d in _mesajlar.mesajlar) SohbetMesaji(d, _benim)];
    if (tumu.isNotEmpty) {
      _servis.enYeniZaman = math.max(_servis.enYeniZaman, tumu.first.zaman);
    }
    _fotograflar.gorunenleriAyikla({for (final m in tumu) m.id});

    final eskiler = {for (final m in _gorunen) m.id};
    final bosken = _gorunen.isEmpty;
    final alttaydi = _altta;
    setState(() {
      _gorunen = [
        for (final m in tumu)
          if (!m.bendenSilindi) m,
      ];
    });
    if (!_mesajlar.ilkYukleme) _ilanKarariVer();

    final enYeni = _gorunen.firstOrNull;
    if (enYeni != null && !eskiler.contains(enYeni.id)) {
      final kisa =
          !_kaydirma.hasClients || _kaydirma.position.maxScrollExtent <= 0;
      if (bosken || (alttaydi && (!_oturdu || kisa))) {
        _capayiTasi();
      } else if (alttaydi || enYeni.benden) {
        _enAltaIn();
      } else {
        _yeniGelen.value += _gorunen
            .takeWhile((m) => !eskiler.contains(m.id))
            .where((m) => !m.benden)
            .length;
      }
    }
    if (!_mesajlar.ilkYukleme && !_mesajlar.onbellekten) _oturdu = true;

    _eskileriTamamla();
    WidgetsBinding.instance.addPostFrameCallback((_) => _gorulduIsaretle());
  }

  /// Son mesajların çoğu "benim için silindi" ise ekran boş kalmasın: birkaç
  /// sayfa kendiliğinden yüklenir (sınırlı, maliyet büyümesin).
  void _eskileriTamamla() {
    if (_gorunen.length >= 15 ||
        _kendiligindenYukleme >= 3 ||
        _mesajlar.ilkYukleme ||
        _mesajlar.onbellekten ||
        _mesajlar.eskilerYukleniyor ||
        _mesajlar.eskilerHatasi != null ||
        !_mesajlar.dahaVar) {
      return;
    }
    _kendiligindenYukleme++;
    scheduleMicrotask(() {
      if (mounted) unawaited(_mesajlar.eskileriYukle());
    });
  }

  void _kaydirildi() {
    final uzak = _alttanUzaklik;
    _asagiDugmesi.value = uzak > 260;
    if (uzak < 120) {
      _yeniGelen.value = 0;
      _gorulduIsaretle();
    }
    // Ters listede extentAfter: yukarıda (daha eski mesajlarda) kalan mesafe.
    if (_kaydirma.position.extentAfter < 700 &&
        _mesajlar.eskilerHatasi == null) {
      unawaited(_mesajlar.eskileriYukle());
    }
  }

  /// Çapayı en yeni mesaja alır: ekran en altta, kaydırma sıfırda.
  void _capayiTasi() {
    final enYeni = _gorunen.firstOrNull;
    if (enYeni == null) return;
    if (_kaydirma.hasClients) _kaydirma.position.correctPixels(0);
    setState(() => _capa = enYeni.zaman);
    _asagiDugmesi.value = false;
    _yeniGelen.value = 0;
    if (_fotograflar.bekleyenler.isNotEmpty) _enAltaIn();
  }

  void _enAltaIn() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_kaydirma.hasClients) return;
      final konum = _kaydirma.position;
      final fotografVar = _fotograflar.bekleyenler.isNotEmpty;
      if (_alttanUzaklik < 1) {
        if (!fotografVar && konum.pixels != 0) _capayiTasi();
        return;
      }
      if (_alttanUzaklik > 2400) {
        // Çok yukarıdan animasyonla inmek yüzlerce mesajı çizdirir.
        fotografVar ? _kaydirma.jumpTo(konum.minScrollExtent) : _capayiTasi();
        return;
      }
      await _kaydirma.animateTo(
        konum.minScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
      if (!mounted || !_kaydirma.hasClients) return;
      if (_alttanUzaklik < 1 && _fotograflar.bekleyenler.isEmpty) {
        _capayiTasi();
      }
    });
  }

  bool get _hepsiOkundu => _gorunen.every(
    (m) => m.benden || m.goruldu || _gorulduYazilan.contains(m.id),
  );

  /// Karşıdan gelen mesajları "görüldü" yapar: yalnızca sohbet gerçekten
  /// ekrandayken; aşağıda bekleyen yeni mesajlar oraya inilince sayılır.
  void _gorulduIsaretle() {
    if (!mounted || !_sayfaUstte) return;
    final uygulama = WidgetsBinding.instance.lifecycleState;
    if (uygulama != null && uygulama != AppLifecycleState.resumed) return;
    final altta = _altta;
    final okunan = [
      for (final m in _gorunen)
        if (!m.benden &&
            !m.goruldu &&
            (altta || m.zaman <= _capa) &&
            _gorulduYazilan.add(m.id))
          m,
    ];
    if (okunan.isNotEmpty) _servis.gorulduYap(okunan);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  GÖNDERME
  // ═══════════════════════════════════════════════════════════════════════════

  String _sonMetin = '';

  void _metinDegisti() {
    final m = _metin.text;
    if (m == _sonMetin) return; // yalnızca imleç oynadı
    _sonMetin = m;
    _gonderilebilirligiYenile();
    if (m.trim().isEmpty) {
      _yazici.durdu();
    } else if (!_girisKapali && !_mesajlar.onbellekten) {
      _yazici.yaziyor();
    }
  }

  void _gonderilebilirligiYenile() =>
      _gonderilebilir.value = _ilanEkli || _metin.text.trim().isNotEmpty;

  PostTeklif? get _ilan {
    final id = widget.teklifPostId;
    if (id == null || id.isEmpty) return null;
    final baslik = widget.teklifPostBaslik?.trim() ?? '';
    return PostTeklif(
      postId: id,
      baslik: baslik.isEmpty ? 'İlan' : baslik,
      resimUrl: widget.teklifPostResim,
      fiyat: widget.teklifPostFiyat,
      kategori: widget.kategori,
      tur: widget.teklifPostTuru,
    );
  }

  /// Sohbetteki son ilan kartı zaten bu ilansa yeniden eklenmez.
  void _ilanKarariVer() {
    final ilan = _ilan;
    if (ilan == null || _ilanKarariVerildi) return;
    final sonKart = _gorunen
        .take(20)
        .where((m) => !m.geriAlindi && m.tur == MesajTuru.ilan)
        .firstOrNull;
    final ekli = sonKart?.ilan?.postId != ilan.postId;
    if (!_mesajlar.onbellekten) _ilanKarariVerildi = true;
    if (ekli != _ilanEkli) setState(() => _ilanEkli = ekli);
    _gonderilebilirligiYenile();
  }

  void _ilaniCikar() {
    setState(() {
      _ilanEkli = false;
      _ilanKarariVerildi = true;
    });
    _gonderilebilirligiYenile();
  }

  void _gonder() {
    final metin = _metin.text.trim();
    // Mesajlar daha gelmeden gönderilirse de hangi ilan olduğu belli olsun.
    final ilanGitsin =
        _ilanEkli || (!_ilanKarariVerildi && _mesajlar.ilkYukleme);
    final ilan = ilanGitsin ? _ilan : null;
    if (_girisKapali || (metin.isEmpty && ilan == null)) return;

    final yanit = _yanit;
    setState(() {
      _yanit = null;
      _ilanEkli = false;
      _ilanKarariVerildi = true;
    });
    _metin.clear();
    _yazici.durdu();

    final onay = ilan == null
        ? _servis.metinGonder(metin, yanit: yanit).onay
        : _servis.ilanGonder(ilan, metin: metin, yanit: yanit).onay;
    unawaited(
      onay.catchError((Object e) {
        _gonderilemedi(e, metin: metin, ilan: ilan != null, yanit: yanit);
      }),
    );
  }

  /// Gönderim reddedildiyse yazılan kaybolmaz: metin, yanıt ve ilan kartı geri
  /// konur. (Çevrimdışıyken mesaj sıraya girer; bu yalnızca gerçek retlerde.)
  void _gonderilemedi(
    Object e, {
    required String metin,
    required bool ilan,
    YanitBilgisi? yanit,
  }) {
    debugPrint('Mesaj gönderilemedi: $e');
    if (!mounted) return;
    final geriKondu = metin.isNotEmpty && _metin.text.trim().isEmpty;
    setState(() {
      if (ilan) _ilanEkli = true;
      _yanit ??= yanit;
    });
    if (geriKondu) {
      _metin.value = TextEditingValue(
        text: metin,
        selection: TextSelection.collapsed(offset: metin.length),
      );
    }
    _gonderilebilirligiYenile();
    final yetki = e is FirebaseException && e.code == 'permission-denied';
    KampusToast.hata(
      'Mesajın gönderilemedi',
      mesaj: yetki
          ? 'Bu kişiye şu an mesaj gönderilemiyor.'
          : geriKondu
          ? 'Yazdığın kutuda duruyor. ${DostcaHata.metin(e)}'
          : DostcaHata.metin(e),
    );
  }

  Future<void> _fotografGonder() async {
    final dosyalar = await FotografSecici.sec(context, enFazla: 5);
    if (dosyalar.isEmpty || !mounted || _girisKapali) return;
    _fotograflar.ekle(dosyalar);
    _enAltaIn();
  }

  void _fotograflarDegisti() {
    if (mounted) setState(() {});
  }

  void _soruyuYaz(String soru) {
    _metin.value = TextEditingValue(
      text: soru,
      selection: TextSelection.collapsed(offset: soru.length),
    );
    _odak.requestFocus();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  MESAJ İŞLEMLERİ
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _secenekler(SohbetMesaji m) async {
    unawaited(HapticFeedback.mediumImpact());
    final secim = await mesajSecenekleri(
      context,
      m,
      yanitlanabilir: !_girisKapali,
    );
    if (secim == null || !mounted) return;
    switch (secim.islem) {
      case MesajIslemi.tepki:
        await _tepkiVer(m, secim.tepki!);
      case MesajIslemi.yanitla:
        _yanitla(m);
      case MesajIslemi.kopyala:
        await Clipboard.setData(ClipboardData(text: m.metin));
        KampusToast.basari('Kopyalandı', ikon: Icons.copy_rounded);
      case MesajIslemi.geriAl:
        await _geriAl(m);
      case MesajIslemi.bendenSil:
        await _bendenSil(m);
    }
  }

  void _yanitla(SohbetMesaji m) {
    if (_girisKapali || m.geriAlindi) return;
    setState(() => _yanit = m.alinti(m.benden ? '' : _ad));
    _odak.requestFocus();
  }

  /// Aynı tepkiye yeniden dokununca kalkar.
  Future<void> _tepkiVer(SohbetMesaji m, String tepki) async {
    if (_girisKapali) return;
    try {
      final islem = _servis.tepkiVer(m, m.tepkim == tepki ? null : tepki);
      unawaited(_mesajlar.tazele(m.ref));
      await islem;
    } catch (e) {
      KampusToast.hata('Tepkin eklenemedi', mesaj: DostcaHata.metin(e));
      unawaited(_mesajlar.tazele(m.ref));
    }
  }

  Future<void> _geriAl(SohbetMesaji m) async {
    final onay = await kampusOnay(
      context,
      baslik: 'Mesaj geri alınsın mı?',
      mesaj:
          'İkinizin ekranından da silinir. Karşı taraf mesajı daha önce '
          'görmüş olabilir.',
      onay: 'Geri Al',
      tehlikeli: true,
      ikon: Icons.undo_rounded,
    );
    if (!onay || !mounted) return;
    final fotograf = m.tur == MesajTuru.fotograf ? m.fotograf : null;
    try {
      final islem = _servis.geriAl(
        m,
        sonMesaj: _mesajlar.mesajlar.firstOrNull?.id == m.id,
      );
      unawaited(_mesajlar.tazele(m.ref));
      final ulasti = await islem;
      if (!ulasti) {
        KampusToast.bilgi(
          'Mesaj geri alınıyor',
          mesaj: 'Bağlantın yavaş; internet gelince tamamlanacak.',
          ikon: Icons.undo_rounded,
        );
      } else if (fotograf != null) {
        unawaited(SohbetFotograflari.dosyayiSil(fotograf, benim: _benim));
      }
    } catch (e) {
      KampusToast.hata('Mesaj geri alınamadı', mesaj: DostcaHata.metin(e));
      unawaited(_mesajlar.tazele(m.ref));
    }
  }

  Future<void> _bendenSil(SohbetMesaji m) async {
    // Son mesajsa listedeki önizleme de bir öncekine döner.
    final sonMesaj = _gorunen.firstOrNull?.id == m.id;
    final onceki = _gorunen.length > 1 ? _gorunen[1] : null;
    Future<void> yaz({required bool geri}) async {
      final islem = _servis.bendenSil(m, geri: geri);
      unawaited(_mesajlar.tazele(m.ref));
      if (sonMesaj) _servis.onizlemeyiYenile(geri ? m : onceki);
      await islem;
    }

    try {
      final islem = yaz(geri: false);
      KampusToast.bilgi(
        'Mesaj silindi',
        mesaj: 'Yalnızca senin ekranından kalktı.',
        ikon: Icons.delete_outline_rounded,
        aksiyonEtiketi: 'Geri Al',
        aksiyon: () => unawaited(
          yaz(geri: true).catchError((Object e) {
            KampusToast.hata('Geri alınamadı', mesaj: DostcaHata.metin(e));
          }),
        ),
      );
      await islem;
    } catch (e) {
      KampusToast.hata('Mesaj silinemedi', mesaj: DostcaHata.metin(e));
      unawaited(_mesajlar.tazele(m.ref));
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  MENÜ
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _engeliKaldir() => EngellemeAkisi.kaldir(
    benim: _benim,
    hedef: widget.hedefUserId,
    kaynak: 'sohbet',
    db: _db,
  );

  Future<void> _engelle() async {
    FocusScope.of(context).unfocus();
    await EngellemeAkisi.engelle(
      context,
      benim: _benim,
      hedef: widget.hedefUserId,
      kaynak: 'sohbet',
      db: _db,
    );
  }

  Future<void> _sohbetiSil() async {
    final onay = await sohbetSilmeOnayi(context, _ad);
    if (!onay || !mounted) return;
    _metin.clear();
    // Uzun sohbetin silinmesi sürebilir; kullanıcı ekranda bekletilmez.
    Navigator.pop(context);
    await sohbetiSil(benim: _benim, diger: widget.hedefUserId, db: _db);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  GÖRÜNÜM
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    if (!_hazir) return Scaffold(backgroundColor: context.kcBg);
    final yanit = _yanit;
    final ilan = _ilanEkli ? _ilan : null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: context.kcBg,
        appBar: _baslik(),
        body: Column(
          children: [
            BaglantiSeridi(
              kopuk: _mesajlar.onbellekten && !_mesajlar.ilkYukleme,
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: () => FocusScope.of(context).unfocus(),
                      child: RepaintBoundary(child: _liste()),
                    ),
                  ),
                  Positioned(
                    right: 14,
                    bottom: 12,
                    child: AsagiDugmesi(
                      gorunur: _asagiDugmesi,
                      yeni: _yeniGelen,
                      onTap: _enAltaIn,
                    ),
                  ),
                ],
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: _karsiYaziyor,
              builder: (_, yaziyor, _) => AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                alignment: Alignment.bottomCenter,
                child: yaziyor && !_girisKapali
                    ? const YaziyorBalonu()
                    : const SizedBox(width: double.infinity),
              ),
            ),
            _altAlan(yanit: yanit, ilan: ilan),
          ],
        ),
      ),
    );
  }

  Widget _altAlan({YanitBilgisi? yanit, PostTeklif? ilan}) {
    final acik = !_girisKapali;
    final sorular =
        acik &&
        _ilan != null &&
        _gorunen.isEmpty &&
        !_mesajlar.ilkYukleme &&
        _mesajlar.hata == null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.kcSurf,
        border: Border(
          top: BorderSide(color: context.kcBord.withValues(alpha: 0.7)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (acik && yanit != null)
                YanitSeridi(
                  yanit: yanit,
                  benimUid: _benim,
                  karsiAd: _ad,
                  onKapat: () => setState(() => _yanit = null),
                ),
              if (acik && ilan != null)
                IlanSeridi(ilan: ilan, onKapat: _ilaniCikar),
              if (sorular)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _metin,
                  builder: (_, m, _) => m.text.isNotEmpty
                      ? const SizedBox(width: double.infinity)
                      : HizliSorular(
                          tur: widget.teklifPostTuru,
                          onSec: _soruyuYaz,
                        ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                child: _giris(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _giris() {
    if (_hesapKapali) {
      return const KapaliGiris(
        ikon: Icons.person_off_outlined,
        metin: 'Bu hesap kapatılmış; yeni mesaj gönderilemez.',
      );
    }
    if (_engelledim) {
      return KapaliGiris(
        ikon: Icons.block_rounded,
        metin: 'Bu kişiyi engelledin.',
        aksiyonEtiketi: 'Engeli Kaldır',
        aksiyon: _engeliKaldir,
      );
    }
    if (_engellendim) {
      return const KapaliGiris(
        ikon: Icons.do_not_disturb_on_outlined,
        metin: 'Bu kişiye şu an mesaj gönderemezsin.',
      );
    }
    return SohbetGirisi(
      metin: _metin,
      odak: _odak,
      gonderilebilir: _gonderilebilir,
      onGonder: _gonder,
      onFotograf: _fotografGonder,
    );
  }

  // ── Başlık ─────────────────────────────────────────────────────────────────

  PreferredSizeWidget _baslik() {
    final kisi = _hedef;
    return AppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: context.kcSurf,
      systemOverlayStyle: context.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      titleSpacing: 0,
      leading: IconButton(
        tooltip: 'Geri',
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        color: context.kcText,
        onPressed: () => Navigator.maybePop(context),
      ),
      title: Semantics(
        button: true,
        onTapHint: 'Profili aç',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _profilAc,
          child: SizedBox(
            height: kToolbarHeight,
            child: Row(
              children: [
                _hesapKapali
                    ? CircleAvatar(
                        radius: 19,
                        backgroundColor: context.kcAlan,
                        child: Icon(
                          Icons.person_off_outlined,
                          color: context.kcSub,
                          size: 19,
                        ),
                      )
                    : KisiAvatari(url: kisi?.foto, ad: kisi?.ad, boyut: 38),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (kisi == null)
                        const IskeletNabzi(child: IskeletKutu(en: 120, boy: 14))
                      else
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                kisi.ad,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: context.kcText,
                                ),
                              ),
                            ),
                            if (_yoneticiyle)
                              const Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(
                                  Icons.verified_rounded,
                                  semanticLabel: 'Resmî hesap',
                                  color: Color(0xFF1D9BF0),
                                  size: 16,
                                ),
                              ),
                          ],
                        ),
                      _durumYazisi(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [_menu()],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Divider(height: 1, thickness: 1, color: context.kcBord),
      ),
    );
  }

  Widget _durumYazisi() {
    if (_hedef == null) return const SizedBox(height: 4);
    return ListenableBuilder(
      listenable: Listenable.merge([_karsiYaziyor, _cevrimici]),
      builder: (context, _) {
        final yaziyor = _karsiYaziyor.value && !_girisKapali;
        final cevrimici = _cevrimici.value;
        final yesil = context.isDark
            ? const Color(0xFF4ADE80)
            : const Color(0xFF15803D);
        final (String metin, Color renk) = _hesapKapali
            ? ('hesap kapatıldı', context.kcSub)
            : yaziyor
            ? ('yazıyor…', context.sohbetVurgu)
            : _yoneticiyle
            ? ('Erzurum Kampüs ekibi', context.kcSub)
            : cevrimici
            ? ('çevrimiçi', yesil)
            : ('çevrimdışı', context.kcSub);
        return Padding(
          padding: const EdgeInsets.only(top: 1),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            layoutBuilder: (simdiki, oncekiler) => Stack(
              alignment: Alignment.centerLeft,
              children: [...oncekiler, ?simdiki],
            ),
            child: Row(
              key: ValueKey(metin),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (cevrimici && !yaziyor && !_hesapKapali && !_yoneticiyle)
                  Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.only(right: 5),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF22C55E),
                    ),
                  ),
                Flexible(
                  child: Text(
                    metin,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: renk,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _menu() {
    PopupMenuItem<VoidCallback> satir(
      IconData ikon,
      String etiket,
      VoidCallback islem, {
      Color? renk,
    }) {
      final c = renk ?? context.kcText;
      return PopupMenuItem(
        value: islem,
        child: Row(
          children: [
            Icon(ikon, size: 20, color: c),
            const SizedBox(width: 12),
            Text(
              etiket,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: c,
              ),
            ),
          ],
        ),
      );
    }

    return PopupMenuButton<VoidCallback>(
      icon: Icon(Icons.more_vert_rounded, color: context.kcText),
      tooltip: 'Seçenekler',
      color: context.kcSurf,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      onSelected: (islem) => islem(),
      itemBuilder: (_) => [
        if (!_hesapKapali)
          satir(Icons.person_outline_rounded, 'Profili Gör', _profilAc),
        if (!_yoneticiyle && !_hesapKapali)
          _engelledim
              ? satir(Icons.lock_open_rounded, 'Engeli Kaldır', _engeliKaldir)
              : satir(Icons.block_rounded, 'Engelle', _engelle),
        // Silinmiş hesap da şikâyet edilebilir: kayıtlar 30 gün saklanır.
        if (!_yoneticiyle)
          satir(
            Icons.flag_outlined,
            'Şikâyet Et',
            () => KullaniciSikayeti.bildir(
              context,
              hedefUid: widget.hedefUserId,
              sohbetId: _servis.sohbetId,
            ),
          ),
        satir(
          Icons.delete_outline_rounded,
          'Sohbeti Sil',
          _sohbetiSil,
          renk: context.kcHata,
        ),
      ],
    );
  }

  // ── Liste ──────────────────────────────────────────────────────────────────

  Widget _liste() {
    final m = _mesajlar;
    final bekleyen = _fotograflar.bekleyenler;
    if (m.ilkYukleme && bekleyen.isEmpty) return const SohbetIskeleti();
    if (_gorunen.isEmpty && bekleyen.isEmpty) {
      return KampusDurumSayfasi(child: _bosGorunum());
    }

    final yeniSayisi = _gorunen.takeWhile((x) => x.zaman > _capa).length;
    final eskiSayisi = _gorunen.length - yeniSayisi;
    return CustomScrollView(
      controller: _kaydirma,
      reverse: true,
      center: _merkez,
      cacheExtent: 500,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverList.builder(
            itemCount: bekleyen.length,
            itemBuilder: (_, i) => GonderilenFotograf(
              key: ObjectKey(bekleyen[i]),
              gonderim: bekleyen[i],
              onTekrar: () => _fotograflar.tekrarDene(bekleyen[i]),
              onVazgec: () => _fotograflar.vazgec(bekleyen[i]),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverList.builder(
            itemCount: yeniSayisi,
            itemBuilder: (_, i) => _satir(yeniSayisi - 1 - i),
          ),
        ),
        SliverPadding(
          key: _merkez,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverList.builder(
            itemCount: eskiSayisi,
            itemBuilder: (_, i) => _satir(yeniSayisi + i),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          sliver: SliverToBoxAdapter(child: _listeBasi()),
        ),
      ],
    );
  }

  /// En eski mesajın üstü: yükleniyor, hata ya da sohbetin başı.
  Widget _listeBasi() {
    final m = _mesajlar;
    if (m.eskilerHatasi != null) {
      return Center(
        child: TextButton.icon(
          onPressed: () => unawaited(m.eskileriYukle()),
          style: TextButton.styleFrom(
            foregroundColor: context.sohbetVurgu,
            minimumSize: const Size(0, 44),
          ),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Eski mesajlar yüklenemedi, tekrar dene'),
        ),
      );
    }
    if (m.dahaVar) {
      return SizedBox(
        height: 40,
        child: m.eskilerYukleniyor
            ? Center(
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    color: context.sohbetVurgu,
                    strokeWidth: 2,
                  ),
                ),
              )
            : null,
      );
    }
    return _guvenlikIpucu();
  }

  static const _grupAraligi = 5 * 60 * 1000;

  static bool _ayniGun(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static bool _ayniGrup(SohbetMesaji eski, SohbetMesaji yeni) =>
      eski.gonderen == yeni.gonderen &&
      yeni.zaman - eski.zaman < _grupAraligi &&
      _ayniGun(eski.tarih, yeni.tarih);

  /// [i]: _gorunen içindeki sıra; 0 en yeni mesaj.
  Widget _satir(int i) {
    final m = _gorunen[i];
    final dahaEski = i + 1 < _gorunen.length ? _gorunen[i + 1] : null;
    final dahaYeni = i > 0 ? _gorunen[i - 1] : null;
    final gunBasi =
        (dahaEski == null && !_mesajlar.dahaVar) ||
        (dahaEski != null && !_ayniGun(dahaEski.tarih, m.tarih));
    return Column(
      key: ValueKey(m.id),
      children: [
        if (gunBasi) GunBasligi(metin: Zaman.gun(m.tarih)),
        KaydirarakYanitla(
          etkin: !_girisKapali && !m.geriAlindi,
          onYanit: () => _yanitla(m),
          child: MesajBalonu(
            mesaj: m,
            benimUid: _benim,
            karsiAd: _ad,
            grupSonu: dahaYeni == null || !_ayniGrup(m, dahaYeni),
            onSecenekler: () => _secenekler(m),
            onFotograf: () => _fotografAc(m),
            onIlan: (id) => _git(PostDetailScreen(postId: id)),
            onTepki: (t) => _tepkiVer(m, t),
          ),
        ),
      ],
    );
  }

  /// Fotoğrafı tam ekranda açar; yana kaydırınca sohbetteki diğer fotoğraflar.
  void _fotografAc(SohbetMesaji m) {
    final fotograflar = [
      for (final x in _gorunen.reversed)
        if (!x.geriAlindi && x.tur == MesajTuru.fotograf) x,
    ];
    ImageDetailScreen.ac(
      context,
      imageUrls: [for (final x in fotograflar) x.fotograf!],
      initialIndex: math.max(0, fotograflar.indexWhere((x) => x.id == m.id)),
    );
  }

  Widget _bosGorunum() {
    if (_mesajlar.hata case final hata?) {
      return KampusDurum.hata(
        hata: hata,
        baslik: 'Mesajlar yüklenemedi',
        tekrar: _mesajlar.tekrarDene,
      );
    }
    if (_mesajlar.onbellekten) {
      return const KampusDurum(
        ikon: Icons.wifi_off_rounded,
        ton: KampusTon.uyari,
        baslik: 'Bağlantı bekleniyor',
        mesaj: 'İnternet gelince mesajların burada görünecek.',
      );
    }
    if (_hesapKapali) {
      return const KampusDurum(
        ikon: Icons.person_off_outlined,
        baslik: 'Bu sohbette mesaj yok',
      );
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        KampusDurum(
          ikon: Icons.forum_rounded,
          baslik: 'İlk mesajı sen yaz',
          mesaj: 'Merak ettiğini sor; cevap gelince sana haber veririz.',
          yogun: true,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: _guvenlikIpucu(),
        ),
      ],
    );
  }

  /// Sohbetin başında bir kez görünen güvenlik hatırlatması. Kapatılınca bir
  /// daha çıkmaz; Kampüs ekibiyle sohbette gösterilmez.
  Widget _guvenlikIpucu() {
    if (_yoneticiyle) return const SizedBox(height: 4);
    return const KampusIpucu(
      ton: KampusTon.bilgi,
      ikon: Icons.shield_outlined,
      baslik: 'Güvenli alışveriş için',
      mesaj:
          'Ürünü görmeden ön ödeme ya da kapora gönderme. '
          'Buluşmaları kampüste, kalabalık yerlerde yap.',
      hatirlaAnahtari: 'sohbet.guvenlikIpucu',
      yogun: true,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Sohbeti silme — sohbet ekranı ve mesaj listesi aynı soruyu sorar
// ─────────────────────────────────────────────────────────────────────────────

Future<bool> sohbetSilmeOnayi(BuildContext context, String ad) => kampusOnay(
  context,
  baslik: 'Sohbet silinsin mi?',
  mesaj:
      'Mesajlar yalnızca senin ekranından silinir; '
      '${ad.isEmpty ? 'karşı taraf' : ad} görmeye devam eder. '
      'Bu işlem geri alınamaz.',
  onay: 'Sil',
  tehlikeli: true,
  ikon: Icons.delete_outline_rounded,
);

/// Siler ve sonucu bildirir. Silindiyse (ya da sıraya alındıysa) `true`.
Future<bool> sohbetiSil({
  required String benim,
  required String diger,
  FirebaseFirestore? db,
}) async {
  try {
    final ulasti = await SohbetTemizleyici.temizle(
      benim: benim,
      diger: diger,
      db: db,
    );
    KampusToast.basari(
      'Sohbet silindi',
      mesaj: ulasti
          ? 'Mesajlar yalnızca senin ekranından kalktı.'
          : 'Bağlantın yavaş; internet gelince tamamlanacak.',
      ikon: Icons.delete_outline_rounded,
    );
    return true;
  } catch (e) {
    debugPrint('Sohbet silinemedi: $e');
    KampusToast.hata('Sohbet silinemedi', mesaj: DostcaHata.metin(e));
    return false;
  }
}
