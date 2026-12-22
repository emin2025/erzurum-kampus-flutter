import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import 'ders_notu.dart';
import 'not_servisi.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  NotYukleyici — notu dosyalarıyla birlikte yayınlar
//
//  Depo düzeni: notes/{uid}/{notId}/
//    not.pdf            PDF (satılıkta yalnızca sahibi okuyabilir)
//    kapak.jpg          isteğe bağlı kapak
//    preview_i.jpg      satılık PDF'in önizlemeleri
//    resim_i.jpg        fotoğraf notunun herkese açık sayfaları
//    kilitli/resim_i.jpg satılık fotoğraf notunun kilitli sayfaları
//
//  Satılık içeriğin bağlantıları herkese açık kayda yazılmaz; yalnızca
//  notes/{id}/private/dosya'da durur ve satıcı onaylayınca sunucu alıcıya
//  verir. Hata ya da iptalde yüklenen dosyalar geri silinir.
// ─────────────────────────────────────────────────────────────────────────────

/// Kullanıcının doldurduğu not.
class NotTaslagi {
  NotTuru tur = NotTuru.pdf;
  PaylasimTuru paylasim = PaylasimTuru.ucretsiz;
  String baslik = '';
  String ders = '';
  String bolum = '';
  String universite = '';
  String donem = '';
  String aciklama = '';
  List<String> etiketler = [];
  double? fiyat;

  File? pdf;
  File? kapak;

  /// Satılık PDF'in önizleme görselleri.
  List<File> onizlemeler = [];

  /// Fotoğraf notunun sayfaları, sırasıyla.
  List<File> fotograflar = [];

  /// Satılık fotoğraf notunda herkese açık ilk sayfa sayısı.
  int acikSayfa = 1;

  bool get satilik => paylasim == PaylasimTuru.satilik;
}

/// Fotoğraf sayfalarının açık / kilitli ayrımı.
typedef FotografBolumu = ({int acik, int kilitli});

abstract final class NotKurallari {
  static const enFazlaFotograf = 20;
  static const enFazlaOnizleme = 5;
  static const enFazlaAcikSayfa = 3;
  static const enFazlaEtiket = 8;
  static const enFazlaPdfMb = 50;
  static const enAzFiyat = 1.0;
  static const enFazlaFiyat = 5000.0;

  /// Ücretsiz notta hepsi açık. Satılıkta en az bir sayfa açık (önizleme),
  /// en az bir sayfa kilitli kalır.
  static FotografBolumu fotograflariBol(
    int toplam, {
    required bool satilik,
    required int acikSayfa,
  }) {
    if (!satilik || toplam <= 1) return (acik: toplam, kilitli: 0);
    final acik = acikSayfa
        .clamp(1, math.min(enFazlaAcikSayfa, toplam - 1))
        .toInt();
    return (acik: acik, kilitli: toplam - acik);
  }

  /// PDF'teki sayfa sayısı (ek paket olmadan): her sayfa nesnesi
  /// "/Type /Page" taşır; "/Type /Pages" kök düğümdür. Bulunamazsa 0.
  static int pdfSayfaSayisi(Uint8List bayt) {
    final metin = latin1.decode(bayt, allowInvalid: true);
    return RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(metin).length;
  }
}

class NotYuklemeIptal implements Exception {
  const NotYuklemeIptal();
  @override
  String toString() => 'Yükleme iptal edildi.';
}

class _Parca {
  _Parca(this.dosya, this.yol, this.tur, this.boyut);
  final File dosya;
  final String yol;
  final String tur;
  final int boyut;
  int aktarilan = 0;
  String? url;
}

class NotYukleyici {
  NotYukleyici({
    FirebaseFirestore? db,
    FirebaseStorage? depo,
    FirebaseAuth? auth,
  }) : _db = db ?? FirebaseFirestore.instance,
       _depo = depo ?? FirebaseStorage.instance,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseStorage _depo;
  final FirebaseAuth _auth;

  static const _ayniAnda = 3;

  final List<UploadTask> _gorevler = [];
  bool _iptal = false;

  /// Süren yüklemeyi durdurur; yüklenen dosyalar silinir.
  void iptalEt() {
    _iptal = true;
    for (final g in _gorevler) {
      g.cancel().ignore();
    }
  }

  /// Notu yayınlar, kimliğini döner. [ilerleme] 0–1 arası.
  Future<String> yukle(
    NotTaslagi t,
    Profilim sahip, {
    required ValueChanged<double> ilerleme,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw FirebaseException(
        plugin: 'notlar',
        code: 'unauthenticated',
        message: 'Oturumun kapanmış; yeniden giriş yapmalısın.',
      );
    }
    _iptal = false;
    final notRef = _db.collection('notes').doc();
    final kok = 'notes/$uid/${notRef.id}';

    // ── Hangi dosya nereye ──────────────────────────────────────────────────
    _Parca parca(File f, String ad) =>
        _Parca(f, '$kok/$ad', _gorselTuru(f.path), f.lengthSync());

    _Parca? pdf;
    _Parca? kapak;
    final onizlemeler = <_Parca>[];
    final acikFotolar = <_Parca>[];
    final kilitliFotolar = <_Parca>[];
    var sayfa = 0;

    if (t.tur == NotTuru.pdf) {
      final dosya = t.pdf!;
      pdf = _Parca(
        dosya,
        '$kok/not.pdf',
        'application/pdf',
        dosya.lengthSync(),
      );
      if (t.kapak != null) kapak = parca(t.kapak!, 'kapak.jpg');
      if (t.satilik) {
        for (var i = 0; i < t.onizlemeler.length; i++) {
          onizlemeler.add(parca(t.onizlemeler[i], 'preview_$i.jpg'));
        }
      }
      sayfa = await _sayfaSay(dosya);
    } else {
      final bolum = NotKurallari.fotograflariBol(
        t.fotograflar.length,
        satilik: t.satilik,
        acikSayfa: t.acikSayfa,
      );
      for (var i = 0; i < t.fotograflar.length; i++) {
        final f = t.fotograflar[i];
        if (i < bolum.acik) {
          acikFotolar.add(parca(f, 'resim_$i.jpg'));
        } else {
          kilitliFotolar.add(parca(f, 'kilitli/resim_$i.jpg'));
        }
      }
    }

    final hepsi = [
      ?pdf,
      ?kapak,
      ...onizlemeler,
      ...acikFotolar,
      ...kilitliFotolar,
    ];
    final toplam = hepsi.fold<int>(0, (s, p) => s + math.max(p.boyut, 1));
    void bildir() => ilerleme(
      (hepsi.fold<int>(0, (s, p) => s + p.aktarilan) / toplam).clamp(0.0, 1.0),
    );

    try {
      // ── Dosyalar (en fazla 3'ü aynı anda) ─────────────────────────────────
      final sira = [...hepsi];
      Future<void> isci() async {
        while (sira.isNotEmpty) {
          if (_iptal) throw const NotYuklemeIptal();
          try {
            await _yukle(sira.removeAt(0), bildir);
          } catch (_) {
            // Biri yüklenemediyse not yayınlanamaz: kalanlar boşuna
            // yüklenmesin, hata hemen söylensin.
            sira.clear();
            for (final g in _gorevler) {
              g.cancel().ignore();
            }
            rethrow;
          }
        }
      }

      await Future.wait(
        List.generate(math.min(_ayniAnda, hepsi.length), (_) => isci()),
      );
      if (_iptal) throw const NotYuklemeIptal();

      // ── Kayıt (tek seferde: not + gizli kopya) ────────────────────────────
      final toplu = _db.batch();
      toplu.set(notRef, {
        'userId': uid,
        'userAd': sahip.ad.isEmpty ? 'Kampüs öğrencisi' : sahip.ad,
        'userPhotoUrl': sahip.foto,
        'baslik': t.baslik.trim(),
        'ders': t.ders.trim(),
        'bolum': t.bolum.trim(),
        'universite': t.universite.trim(),
        'donem': t.donem,
        'aciklama': t.aciklama.trim(),
        'etiketler': t.etiketler,
        'paylasimTuru': t.paylasim.kayit,
        'notTuru': t.tur.kayit,
        if (t.satilik && t.fiyat != null) 'fiyat': t.fiyat,
        if (t.tur == NotTuru.fotograf) 'icerik': t.aciklama.trim(),
        'resimler': [for (final p in acikFotolar) p.url!],
        if (pdf != null && !t.satilik) 'dosyaUrl': pdf.url,
        'kapakResmiUrl': ?kapak?.url,
        'previewResimler': [for (final p in onizlemeler) p.url!],
        'kilitliResimSayisi': kilitliFotolar.length,
        'sayfaSayisi': t.tur == NotTuru.pdf
            ? sayfa
            : acikFotolar.length + kilitliFotolar.length,
        'indirmeSayisi': 0,
        'begeniSayisi': 0,
        'talepSayisi': 0,
        'durum': NotDurumu.yayinda,
        'timestamp': FieldValue.serverTimestamp(),
      });
      if (t.satilik) {
        toplu.set(notRef.collection('private').doc('dosya'), {
          'url': ?pdf?.url,
          if (kilitliFotolar.isNotEmpty)
            'resimler': [for (final p in kilitliFotolar) p.url!],
          'ts': FieldValue.serverTimestamp(),
        });
        if (pdf != null) {
          // Eski sürümün satıcı ekranı onay verirken bağlantıyı buradan okur.
          toplu.set(
            _db
                .collection('users')
                .doc(uid)
                .collection('notePdfs')
                .doc(notRef.id),
            {'url': pdf.url, 'ts': FieldValue.serverTimestamp()},
          );
        }
      }
      // Bağlantı tam bu anda koparsa kayıt sırada bekler, sonra gönderilir.
      await DostcaHata.yaz(toplu.commit(), sure: const Duration(seconds: 20));
      ilerleme(1);
      NotOlaylari.bildir();
      return notRef.id;
    } catch (e) {
      await _temizle(hepsi);
      if (_iptal) throw const NotYuklemeIptal();
      rethrow;
    } finally {
      _gorevler.clear();
    }
  }

  Future<void> _yukle(_Parca p, VoidCallback bildir) async {
    final ref = _depo.ref(p.yol);
    final bilgi = SettableMetadata(contentType: p.tur);
    if (_iptal) throw const NotYuklemeIptal();
    final gorev = ref.putFile(p.dosya, bilgi);
    _gorevler.add(gorev);
    final dinleyici = gorev.snapshotEvents.listen((s) {
      p.aktarilan = s.bytesTransferred;
      bildir();
    }, onError: (_) {});
    try {
      await gorev;
      p.aktarilan = p.boyut;
      bildir();
      p.url = await ref.getDownloadURL();
    } finally {
      await dinleyici.cancel();
    }
  }

  /// Yarım kalan yüklemenin dosyalarını siler (en iyi çabayla).
  Future<void> _temizle(List<_Parca> parcalar) async {
    await Future.wait(
      parcalar.map((p) async {
        try {
          await _depo.ref(p.yol).delete();
        } catch (_) {
          // Hiç yüklenmemiş olabilir.
        }
      }),
    );
  }

  static Future<int> _sayfaSay(File pdf) async {
    try {
      if (pdf.lengthSync() > 30 * 1024 * 1024) return 0;
      final bayt = await pdf.readAsBytes();
      return await compute(NotKurallari.pdfSayfaSayisi, bayt);
    } catch (_) {
      return 0;
    }
  }

  static String _gorselTuru(String yol) {
    final k = yol.toLowerCase();
    if (k.endsWith('.png')) return 'image/png';
    if (k.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}
