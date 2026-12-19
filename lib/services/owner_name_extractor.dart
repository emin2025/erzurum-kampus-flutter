// ─────────────────────────────────────────────────────────────────────────────
//  owner_name_extractor.dart — OCR metninden eşya sahibinin adını çıkarır
//
//  Saf Dart'tır (ML Kit / Flutter bağımlılığı yok), bu yüzden birim testlerle
//  doğrulanır (test/owner_name_extractor_test.dart).
//
//  Stratejiler (güvenilirlik sırasıyla):
//   1. Etiket   : "Adı Soyadı: Nihat Doğan", "İsim: ...", "Ad Soyad" + alt satır
//   2. Kimlik   : "Soyadı / Surname" ↵ DOĞAN  +  "Adı / Given Name(s)" ↵ NİHAT
//   3. MRZ      : kimlik kartı arkasındaki "DOGAN<<NIHAT<<<<<<<<<" satırı
//   4. Ehliyet  : "1. DOĞAN"  +  "2. NİHAT"
//   5. Satır    : etiketsiz, 2–3 kelimelik ve yaygın bir adla başlayan satır
//
//  İlk dördü yapısal kanıta dayandığı için "yüksek" güvenlidir ve alan otomatik
//  doldurulabilir. Satır tahmini yalnızca "öneri" olarak sunulur; kullanıcı
//  dokunup onaylamadan kimseye bildirim gitmez (ör. kitap kapağındaki yazar adı
//  yanlışlıkla sahip sanılmasın).
// ─────────────────────────────────────────────────────────────────────────────

import 'package:erzurum_kampus/core/turkce.dart';

enum IsimGuveni { yuksek, orta }

enum IsimKaynagi { etiket, kimlikKarti, mrz, ehliyet, satir }

class IsimAdayi {
  const IsimAdayi({
    required this.isim,
    required this.guven,
    required this.kaynak,
  });

  /// Gösterime hazır isim: "Nihat Doğan".
  final String isim;
  final IsimGuveni guven;
  final IsimKaynagi kaynak;

  /// Karşılaştırma anahtarı: "nihat dogan".
  String get anahtar => Turkce.aramaAnahtari(isim);

  bool get kesin => guven == IsimGuveni.yuksek;

  @override
  String toString() => 'IsimAdayi($isim, ${guven.name}, ${kaynak.name})';
}

abstract final class OwnerNameExtractor {
  /// Bir görseldeki ham OCR metninden isim adaylarını çıkarır
  /// (en güvenilir aday ilk sırada, aynı kişi tek kez).
  static List<IsimAdayi> cikar(String hamMetin) {
    final metin = hamMetin.trim();
    if (metin.isEmpty) return const [];

    // Metinde hiç Türkçe harf yoksa (ör. banka kartı) büyük "I" → "i" okunur.
    final asciiKaynak = !Turkce.turkceHarfVar(metin);

    final satirlar = metin
        .split(RegExp(r'\r?\n'))
        .map(Turkce.sadelestir)
        .where((s) => s.isNotEmpty)
        .toList();
    final katli = satirlar.map(_katla).toList();

    final adaylar = <IsimAdayi>[];
    void ekle(String ham, IsimGuveni guven, IsimKaynagi kaynak,
        {bool ascii = false}) {
      final isim = Turkce.isimFormatla(ham, asciiKaynak: asciiKaynak || ascii);
      if (_gecerliTamIsim(isim)) {
        adaylar.add(IsimAdayi(isim: isim, guven: guven, kaynak: kaynak));
      }
    }

    // ── 1–2. Etiketli satırlar ────────────────────────────────────────────
    String? verilenAd;
    String? soyad;
    for (var i = 0; i < satirlar.length; i++) {
      final k        = katli[i];
      final orijinal = satirlar[i];
      final sonraki  = i + 1 < satirlar.length ? satirlar[i + 1] : null;

      final tam = _tamIsimEtiketi.firstMatch(k);
      if (tam != null) {
        final ayniSatir = _isimKelimeleri(orijinal.substring(tam.end), enFazla: 3);
        if (ayniSatir.length >= 2) {
          ekle(ayniSatir.join(' '), IsimGuveni.yuksek, IsimKaynagi.etiket);
        } else if (ayniSatir.isEmpty && sonraki != null) {
          final alt = _isimKelimeleri(sonraki, enFazla: 3, tamSatir: true);
          if (alt.length >= 2) {
            ekle(alt.join(' '), IsimGuveni.yuksek, IsimKaynagi.etiket);
          }
        }
        continue;
      }

      final sy = _soyadEtiketi.firstMatch(k);
      if (sy != null) {
        soyad ??= _etiketDegeri(orijinal.substring(sy.end), sonraki);
        continue;
      }

      final ad = _adEtiketi.firstMatch(k);
      if (ad != null) {
        verilenAd ??= _etiketDegeri(orijinal.substring(ad.end), sonraki);
        continue;
      }
    }
    if (verilenAd != null && soyad != null) {
      ekle('$verilenAd $soyad', IsimGuveni.yuksek, IsimKaynagi.kimlikKarti);
    }

    // ── 3. MRZ (kimlik kartı arka yüzü) ──────────────────────────────────
    for (final s in satirlar) {
      final m = _mrz.firstMatch(s.replaceAll(' ', '').toUpperCase());
      if (m == null) continue;
      final mrzSoyad = m.group(1)!.replaceAll('<', ' ');
      final mrzAd    = m.group(2)!.replaceAll('<', ' ');
      ekle('$mrzAd $mrzSoyad', IsimGuveni.yuksek, IsimKaynagi.mrz, ascii: true);
    }

    // ── 4. Ehliyet ("1. SOYAD" / "2. AD") ────────────────────────────────
    if (_ehliyetBaglami.hasMatch(katli.join('\n'))) {
      String? eSoyad;
      String? eAd;
      for (var i = 0; i < satirlar.length; i++) {
        final m1 = _ehliyetSoyad.firstMatch(katli[i]);
        if (m1 != null) {
          final d = _isimKelimeleri(satirlar[i].substring(m1.end), enFazla: 2);
          if (d.isNotEmpty) eSoyad ??= d.join(' ');
          continue;
        }
        final m2 = _ehliyetAd.firstMatch(katli[i]);
        if (m2 != null) {
          final d = _isimKelimeleri(satirlar[i].substring(m2.end), enFazla: 2);
          if (d.isNotEmpty) eAd ??= d.join(' ');
        }
      }
      if (eAd != null && eSoyad != null) {
        ekle('$eAd $eSoyad', IsimGuveni.yuksek, IsimKaynagi.ehliyet);
      }
    }

    // ── 5. Satır tahmini (yalnızca öneri) ────────────────────────────────
    for (final s in satirlar) {
      final kelimeler = _isimKelimeleri(s, enFazla: 3, tamSatir: true);
      if (kelimeler.length < 2) continue;
      if (!_harfDuzeniTutarli(kelimeler)) continue;
      final ilkAdBilinen = _yayginAdlar.contains(Turkce.aramaAnahtari(kelimeler[0]));
      final ikinciAdBilinen = kelimeler.length == 3 &&
          _yayginAdlar.contains(Turkce.aramaAnahtari(kelimeler[1]));
      if (!ilkAdBilinen && !ikinciAdBilinen) continue;
      ekle(kelimeler.join(' '), IsimGuveni.orta, IsimKaynagi.satir);
    }

    return birlestir(adaylar);
  }

  /// Birden çok görselden gelen adayları birleştirir: aynı kişi tek kez,
  /// en yüksek güvenle ve mümkünse Türkçe karakterli yazımıyla kalır.
  static List<IsimAdayi> birlestir(Iterable<IsimAdayi> adaylar, {int enFazla = 4}) {
    final gruplar = <String, List<IsimAdayi>>{};
    for (final a in adaylar) {
      final anahtar = a.anahtar;
      if (anahtar.isEmpty) continue;
      (gruplar[anahtar] ??= []).add(a);
    }

    final sonuc = <(int, IsimAdayi)>[];
    var sira = 0;
    for (final grup in gruplar.values) {
      final enGuvenli = grup.reduce((x, y) =>
          _oncelik(y) < _oncelik(x) ? y : x);
      final yazim = grup.firstWhere(
        (a) => Turkce.turkceHarfVar(a.isim),
        orElse: () => enGuvenli,
      ).isim;
      sonuc.add((
        sira++,
        IsimAdayi(isim: yazim, guven: enGuvenli.guven, kaynak: enGuvenli.kaynak),
      ));
    }

    // Dart'ın sort'u kararlı değildir: eşit öncelikte bulunma sırası korunsun.
    sonuc.sort((x, y) {
      final fark = _oncelik(x.$2).compareTo(_oncelik(y.$2));
      return fark != 0 ? fark : x.$1.compareTo(y.$1);
    });
    return sonuc.take(enFazla).map((e) => e.$2).toList();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  Yardımcılar
  // ══════════════════════════════════════════════════════════════════════════

  static int _oncelik(IsimAdayi a) {
    final guven = a.guven == IsimGuveni.yuksek ? 0 : 10;
    final kaynak = switch (a.kaynak) {
      IsimKaynagi.etiket      => 0,
      IsimKaynagi.kimlikKarti => 0,
      IsimKaynagi.mrz         => 1,
      IsimKaynagi.ehliyet     => 1,
      IsimKaynagi.satir       => 2,
    };
    return guven + kaynak;
  }

  /// Etiketin değeri: aynı satırdaysa oradan, değilse bir alt satırdan.
  static String? _etiketDegeri(String ayniSatir, String? sonraki) {
    final d = _isimKelimeleri(ayniSatir, enFazla: 2);
    if (d.isNotEmpty) return d.join(' ');
    if (sonraki == null) return null;
    final alt = _isimKelimeleri(sonraki, enFazla: 2, tamSatir: true);
    return alt.isEmpty ? null : alt.join(' ');
  }

  /// Metnin başındaki ardışık isim kelimelerini döndürür.
  /// [tamSatir] true ise satırın tamamı isimden oluşmalıdır; aksi hâlde boş döner.
  static List<String> _isimKelimeleri(String metin,
      {required int enFazla, bool tamSatir = false}) {
    final kelimeler = metin
        .split(RegExp(r'\s+'))
        .map((k) => k.replaceAll(_kenarNoktalama, ''))
        .where((k) => k.isNotEmpty)
        .toList();

    final sonuc = <String>[];
    for (final k in kelimeler) {
      final gecerli = k.length >= 2 &&
          k.length <= 20 &&
          _isimKelimesi.hasMatch(k) &&
          !_gurultu.contains(Turkce.aramaAnahtari(k));
      if (!gecerli) {
        if (tamSatir) return const [];
        break;
      }
      sonuc.add(k);
      if (sonuc.length > enFazla) return tamSatir ? const [] : sonuc.sublist(0, enFazla);
    }
    return sonuc;
  }

  /// Etiketsiz satırlarda kelimeler ya TAMAMEN BÜYÜK ya da Baş Harfi Büyük olmalı.
  static bool _harfDuzeniTutarli(List<String> kelimeler) {
    final hepsiBuyuk = kelimeler.every((k) => k == Turkce.buyuk(k));
    if (hepsiBuyuk) return true;
    return kelimeler.every((k) {
      final ilk = k[0];
      final kalan = k.substring(1);
      return ilk == Turkce.buyuk(ilk) && kalan == Turkce.kucuk(kalan);
    });
  }

  static bool _gecerliTamIsim(String isim) {
    final kelimeler = isim.split(' ');
    if (kelimeler.length < 2 || kelimeler.length > 4) return false;
    if (isim.length < 5 || isim.length > 50) return false;
    return kelimeler.every((k) => k.length >= 2);
  }

  /// Aynı uzunlukta, küçük harfli ve aksansız kopya üretir. Regex'ler bu kopya
  /// üzerinde çalışır; eşleşme konumları orijinal metne birebir karşılık gelir.
  static String _katla(String s) {
    final buf = StringBuffer();
    for (final birim in s.codeUnits) {
      final ch = String.fromCharCode(birim);
      final karsilik = _katlamaHaritasi[ch];
      if (karsilik != null) {
        buf.write(karsilik);
      } else {
        final kucukHal = ch.toLowerCase();
        buf.write(kucukHal.length == 1 ? kucukHal : ch);
      }
    }
    return buf.toString();
  }

  static const Map<String, String> _katlamaHaritasi = {
    'İ': 'i', 'I': 'i', 'ı': 'i', 'Ç': 'c', 'ç': 'c', 'Ğ': 'g', 'ğ': 'g',
    'Ö': 'o', 'ö': 'o', 'Ş': 's', 'ş': 's', 'Ü': 'u', 'ü': 'u',
    'Â': 'a', 'â': 'a', 'Î': 'i', 'î': 'i', 'Û': 'u', 'û': 'u',
  };

  // ══════════════════════════════════════════════════════════════════════════
  //  Desenler (katlanmış metin üzerinde çalışır: küçük harf, aksansız)
  // ══════════════════════════════════════════════════════════════════════════

  static final RegExp _isimKelimesi =
      RegExp(r"^[A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû]+(?:-[A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû]+)?$");

  static final RegExp _kenarNoktalama =
      RegExp(r'''^[\s.,:;'"’`|/\\()\[\]{}*_+=!?]+|[\s.,:;'"’`|/\\()\[\]{}*_+=!?]+$''');

  /// "adi soyadi", "ad soyad", "ad-soyad", "adi ve soyadi", "isim soyisim",
  /// "isim", "name surname", "full name", "name:", "sahibi", "owner"
  static final RegExp _tamIsimEtiketi = RegExp(
    r'^(?:ogrenci(?:nin)?\s+)?'
    r'(?:adi?\s*(?:ve\s+|[-/]\s*)?soyadi?'
    r'|isim\s*(?:[-/]\s*)?soyisim'
    r'|isim'
    r'|name\s*(?:[-/]\s*)?surname'
    r'|full\s*name'
    r'|name(?=\s*:)'
    r'|sahibi?'
    r'|owner)'
    r'(?![a-z])\s*[:;.\-–]?\s*',
  );

  /// "soyadi", "soyadi / surname", "surname", "last name"
  static final RegExp _soyadEtiketi = RegExp(
    r'^(?:soyadi?|surname|last\s*name)'
    r'(?:\s*/\s*(?:soyadi?|surname|last\s*name))?'
    r'(?![a-z])\s*[:;.\-–]?\s*',
  );

  /// "adi", "adi / given name(s)", "given names", "first name"
  static final RegExp _adEtiketi = RegExp(
    r'^(?:adi?|given\s*names?(?:\s*\(s\))?|first\s*name)'
    r'(?:\s*/\s*(?:adi?|given\s*names?(?:\s*\(s\))?|first\s*name|name))?'
    r'(?![a-z(])\s*[:;.\-–]?\s*',
  );

  /// TD1 MRZ isim satırı: SOYAD<<AD<IKINCI<AD<<<<<
  static final RegExp _mrz = RegExp(r'^([A-Z]{2,}(?:<[A-Z]{2,})*)<<([A-Z]{2,}(?:<[A-Z]{2,})*)<*$');

  static final RegExp _ehliyetBaglami = RegExp(r'surucu|driving|licen[cs]e|ehliyet');
  static final RegExp _ehliyetSoyad   = RegExp(r'^1\s*[.,]\s*');
  static final RegExp _ehliyetAd      = RegExp(r'^2\s*[.,]\s*');

  // ══════════════════════════════════════════════════════════════════════════
  //  Sözlükler (aramaAnahtari biçiminde: küçük harf, aksansız)
  // ══════════════════════════════════════════════════════════════════════════

  /// İsim olamayacak kart/kurum/marka kelimeleri.
  static const Set<String> _gurultu = {
    // kimlik & kart
    't', 'c', 'tc', 'turkiye', 'turk', 'cumhuriyeti', 'cumhuriyet', 'republic', 'of', 'turkey',
    'kimlik', 'identity', 'kart', 'karti', 'card', 'kimlikkarti', 'ogrenci', 'ogrencisi', 'student',
    'personel', 'staff', 'akademik', 'idari',
    'gecerlilik', 'gecerli', 'valid', 'until', 'tarih', 'tarihi', 'date', 'birth', 'dogum',
    'cinsiyet', 'cinsiyeti', 'gender', 'sex', 'seri', 'no', 'numara', 'numarasi', 'number',
    'document', 'belge', 'belgesi', 'surname', 'soyad', 'soyadi', 'ad', 'adi', 'name', 'names',
    'given', 'uyruk', 'uyrugu', 'nationality', 'imza', 'signature', 'anne', 'baba', 'mother',
    'father', 'kan', 'grubu', 'rh', 'veren', 'makam', 'authority',
    // üniversite & kurum
    'universite', 'universitesi', 'university', 'teknik', 'technical', 'erzurum', 'ataturk',
    'kampus', 'kampusu', 'campus', 'fakulte', 'fakultesi', 'faculty', 'bolum', 'bolumu',
    'department', 'muhendislik', 'muhendisligi', 'engineering', 'egitim', 'egitimi', 'tip',
    'hukuk', 'iktisat', 'isletme', 'edebiyat', 'fen', 'saglik', 'bilimleri', 'bilimler',
    'sciences', 'science', 'enstitu', 'enstitusu', 'institute', 'meslek', 'yuksekokulu',
    'yuksekokul', 'okul', 'okulu', 'lise', 'lisesi', 'school', 'college', 'rektor', 'rektorlugu',
    'dekan', 'mudur', 'muduru', 'mudurlugu', 'baskanligi', 'genel', 'il', 'ilce', 'merkez',
    'merkezi', 'center', 'centre', 'kutuphane', 'library', 'hastane', 'hospital', 'belediye',
    'belediyesi', 'buyuksehir', 'ulasim', 'otobus', 'abone', 'istanbulkart', 'erzurumkart',
    // banka
    'banka', 'bank', 'bankasi', 'visa', 'mastercard', 'maestro', 'troy', 'debit', 'credit',
    'kredi', 'bankamatik', 'platinum', 'gold', 'classic', 'business', 'ziraat', 'garanti',
    'bbva', 'akbank', 'yapi', 'isbank', 'isbankasi', 'halkbank', 'vakifbank', 'qnb',
    'finansbank', 'denizbank', 'enpara', 'papara', 'ininal', 'teb', 'ing', 'hsbc', 'kuveyt',
    'albaraka', 'thru', 'member', 'since',
    // ehliyet
    'ehliyet', 'surucu', 'driving', 'licence', 'license', 'sinif', 'class',
    // marka & ürün
    'samsung', 'apple', 'iphone', 'ipad', 'galaxy', 'xiaomi', 'redmi', 'huawei', 'oppo', 'vivo',
    'realme', 'honor', 'nokia', 'sony', 'lenovo', 'asus', 'acer', 'dell', 'hp', 'casper',
    'monster', 'msi', 'jbl', 'airpods', 'beats', 'nike', 'adidas', 'puma', 'converse', 'vans',
    'zara', 'mavi', 'lcw', 'defacto', 'koton', 'made', 'in', 'china', 'model', 'serial', 'kg',
    'cm', 'ml', 'gb', 'tb', 'pro', 'max', 'mini', 'plus', 'ultra',
    // iletişim
    'adres', 'address', 'tel', 'telefon', 'phone', 'email', 'mail', 'www', 'com',
  };

  /// Yaygın Türkçe ilk adlar — etiketsiz satırları "isim olabilir" diye
  /// önermek için kullanılır.
  static const Set<String> _yayginAdlar = {
    // erkek
    'ahmet', 'mehmet', 'mustafa', 'ali', 'huseyin', 'hasan', 'ibrahim', 'ismail', 'osman',
    'yusuf', 'murat', 'omer', 'ramazan', 'halil', 'suleyman', 'abdullah', 'mahmut', 'recep',
    'salih', 'fatih', 'kadir', 'emre', 'hakan', 'adem', 'kemal', 'yasar', 'bayram', 'burak',
    'serkan', 'sinan', 'ugur', 'volkan', 'yunus', 'enes', 'furkan', 'emir', 'eren', 'berkay',
    'baris', 'berk', 'can', 'cem', 'cemal', 'cengiz', 'deniz', 'dogan', 'efe', 'ege', 'emin',
    'engin', 'erdem', 'erkan', 'ersin', 'erhan', 'ercan', 'fikret', 'gokhan', 'gokay', 'hamza',
    'harun', 'ilker', 'ilhan', 'kaan', 'kerem', 'koray', 'levent', 'mert', 'metin', 'muhammed',
    'muhammet', 'nihat', 'nuri', 'oguz', 'oguzhan', 'okan', 'onur', 'orhan', 'ozan', 'ozgur',
    'sefa', 'selim', 'semih', 'serdar', 'sercan', 'serhat', 'taha', 'talha', 'tamer', 'tarik',
    'taner', 'tolga', 'tugay', 'tuncay', 'turgut', 'umut', 'yavuz', 'yigit', 'yasin', 'zafer',
    'zeki', 'abdulkadir', 'abdurrahman', 'alper', 'alp', 'arda', 'atakan', 'aykut', 'batuhan',
    'bekir', 'bilal', 'cihan', 'caner', 'cagri', 'cagatay', 'davut', 'ekrem', 'ender', 'erol',
    'eyup', 'faruk', 'ferhat', 'fuat', 'haluk', 'hilmi', 'ilyas', 'kenan', 'kursat', 'mesut',
    'mithat', 'necati', 'nevzat', 'rifat', 'sadik', 'sami', 'savas', 'seyit', 'sukru', 'sener',
    'tayfun', 'tuna', 'tunahan', 'ufuk', 'utku', 'veli', 'yakup', 'zekeriya', 'irfan', 'eray',
    'anil', 'ayhan', 'baran', 'berkan', 'alperen', 'ahmed', 'mehmed', 'muhsin', 'nurettin',
    'nusret', 'orkun', 'polat', 'rasim', 'resul', 'riza', 'sabri', 'sait', 'samet', 'sedat',
    'selcuk', 'selahattin', 'serhan', 'sezgin', 'suat', 'sahin', 'tahsin', 'tevfik', 'tuncer',
    'yalcin', 'yilmaz', 'yucel', 'zeynel', 'asaf', 'bugra', 'doruk', 'egemen', 'emrah', 'erdal',
    'erdinc', 'ertugrul', 'gurkan', 'hikmet', 'ihsan', 'kaya', 'mirac', 'nazim', 'necmettin',
    'oktay', 'onder', 'ozkan', 'rahmi', 'recai', 'sefer', 'sezai', 'tekin', 'tugrul', 'umit',
    'vedat', 'yahya', 'yaman', 'yigitcan', 'yusufcan', 'mertcan', 'emircan', 'ozgun', 'kutay',
    // kadın
    'ayse', 'fatma', 'emine', 'hatice', 'zeynep', 'elif', 'meryem', 'sultan', 'hanife', 'zehra',
    'esra', 'merve', 'busra', 'ozlem', 'ebru', 'seda', 'derya', 'dilek', 'gamze', 'gul', 'gulsen',
    'hacer', 'havva', 'hulya', 'kubra', 'leyla', 'melek', 'melike', 'nur', 'nurcan', 'ozge',
    'pinar', 'rabia', 'sevgi', 'sibel', 'songul', 'tugba', 'yasemin', 'yeliz', 'yildiz', 'asli',
    'aylin', 'ayten', 'beyza', 'buse', 'burcu', 'ceren', 'cansu', 'damla', 'defne', 'dilara',
    'duygu', 'ece', 'eda', 'ela', 'elcin', 'esin', 'eylul', 'gizem', 'gozde', 'hande', 'ilayda',
    'irem', 'kader', 'ipek', 'melis', 'meltem', 'nazli', 'nehir', 'nil', 'nisa', 'oya', 'selin',
    'selen', 'sena', 'sevda', 'simge', 'sude', 'tuba', 'tulay', 'yagmur', 'zuhal', 'arzu',
    'asena', 'aysegul', 'aysenur', 'azra', 'belgin', 'berna', 'betul', 'bilge', 'cagla', 'didem',
    'emel', 'esma', 'feyza', 'filiz', 'funda', 'gulay', 'gulsah', 'hilal', 'kevser', 'mine',
    'nergis', 'nesrin', 'nihal', 'nilay', 'nilufer', 'saadet', 'safiye', 'saliha', 'selda',
    'semra', 'serap', 'serpil', 'sinem', 'sumeyye', 'sule', 'tuana', 'umran', 'zerrin', 'zeliha',
    'zubeyde', 'ruveyda', 'rumeysa', 'elanur', 'ecrin', 'asya', 'miray', 'ilknur', 'nisanur',
    'beyzanur', 'aleyna', 'aysun', 'birsen', 'ceyda', 'figen', 'guler', 'gulten', 'necla',
    'nermin', 'perihan', 'reyhan', 'sevim', 'seher', 'tulin', 'yesim', 'yeter', 'zekiye',
    'zumra', 'melisa', 'medine', 'muge', 'neslihan', 'nesibe', 'ozden', 'sevil', 'sevinc',
    'sabriye', 'serife', 'tulya', 'ummuhan', 'ilkay', 'irmak', 'isik', 'dilan', 'helin',
    'zelal', 'berfin', 'rojda', 'ezgi', 'begum', 'cemre', 'nisan', 'naz', 'lal', 'ada', 'alya',
    'ebrar', 'hira', 'kubranur', 'mihriban', 'nursena', 'sila', 'tuval', 'yaren', 'zeren',
  };
}
