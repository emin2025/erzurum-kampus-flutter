import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/sohbet_mesajlari.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Sohbet mesajının ekranda gereken hâli
//
//  Alanlar tek yerde, güvenli biçimde okunur: eski sürümlerin yazdığı eksik
//  ya da farklı türde bir alan ekranı çökertmez.
// ─────────────────────────────────────────────────────────────────────────────

String? _dolu(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

/// Sohbete eklenen ilan kartı.
@immutable
class PostTeklif {
  const PostTeklif({
    required this.postId,
    required this.baslik,
    this.resimUrl,
    this.fiyat,
    this.kategori,
    this.tur,
  });

  factory PostTeklif.fromMap(Map<Object?, Object?> map) => PostTeklif(
    postId: _dolu(map['postId']) ?? '',
    baslik: _dolu(map['baslik']) ?? 'İlan',
    resimUrl: _dolu(map['resimUrl']),
    fiyat: _dolu(map['fiyat']),
    kategori: _dolu(map['kategori']),
    tur: _dolu(map['tur']),
  );

  final String postId;
  final String baslik;
  final String? resimUrl;
  final String? fiyat;
  final String? kategori;

  /// İlanın paylaşım türü ('İkinci El Eşya' | 'Bağış' | 'Kayıp Eşya').
  /// Eski mesajlarda yoktur.
  final String? tur;

  /// Kartın üstündeki rozet: kayıp eşya ya da bağış sohbetine "teklif"
  /// denmesin. Türü bilinmeyen eski mesajlar "Teklif" olarak kalır.
  String get rozet => switch (tur) {
    'Kayıp Eşya' => 'Kayıp Eşya',
    'Bağış' => 'Bağış',
    _ => 'Teklif',
  };

  /// Rozetin ikonu — ilan verme ekranındaki tür ikonlarıyla aynı.
  IconData get rozetIkonu => switch (tur) {
    'Kayıp Eşya' => Icons.search_rounded,
    'Bağış' => Icons.volunteer_activism_rounded,
    _ => Icons.sell_rounded,
  };

  Map<String, dynamic> toMap() => {
    'postId': postId,
    'baslik': baslik,
    'resimUrl': resimUrl,
    'fiyat': fiyat,
    'kategori': kategori,
    'tur': ?tur,
  };
}

/// İlan kartında gösterilecek fiyat yazısı.
/// Fiyat yoksa ('-' ya da boş) null döner ve satır gizlenir; sayısal değere
/// ₺ eklenir; 'Ücretsiz' gibi bir yazı olduğu gibi gösterilir.
String? teklifFiyatYazisi(String? fiyat) {
  final v = fiyat?.trim();
  if (v == null || v.isEmpty || v == '-') return null;
  if (v.startsWith('₺') || v.endsWith('₺')) return v;
  final sayisal = RegExp(r'^[\d.,\s]+$').hasMatch(v);
  return sayisal ? '$v ₺' : v;
}

/// Yanıtlanan mesajın alıntısı.
@immutable
class YanitBilgisi {
  const YanitBilgisi({
    required this.gonderen,
    required this.ad,
    required this.metin,
    this.fotograf,
    this.fotografMi = false,
  });

  factory YanitBilgisi.fromMap(Map<Object?, Object?> map) => YanitBilgisi(
    gonderen: _dolu(map['senderId']) ?? '',
    ad: _dolu(map['senderName']) ?? '',
    metin: _dolu(map['message']) ?? '',
    fotograf: _dolu(map['imageUrl']),
    fotografMi: map['messageType'] == 'image',
  );

  final String gonderen;
  final String ad;
  final String metin;
  final String? fotograf;
  final bool fotografMi;

  String get ozet => fotografMi ? 'Fotoğraf' : (metin.isEmpty ? '…' : metin);

  Map<String, dynamic> toMap() => {
    'senderId': gonderen,
    'senderName': ad,
    'message': metin,
    'messageType': fotografMi ? 'image' : 'text',
    'imageUrl': fotograf,
  };
}

enum MesajTuru { metin, fotograf, ilan, kayipKarti }

@immutable
class SohbetMesaji {
  SohbetMesaji(this.belge, this._benim)
    : _veri = belge.data() ?? const <String, dynamic>{};

  /// Yazı eklemeden gönderilen ilan kartının mesajı. Eski sürümler bu metni
  /// tanıyıp gizlediği için değiştirilmez.
  static const yazisizIlan = 'Teklif Verdi';

  final MesajBelgesi belge;
  final String _benim;
  final Map<String, dynamic> _veri;

  String get id => belge.id;
  DocumentReference<Map<String, dynamic>> get ref => belge.reference;

  String get gonderen => _dolu(_veri['senderId']) ?? '';
  bool get benden => gonderen == _benim;
  int get zaman => (_veri['timestamp'] as num?)?.toInt() ?? 0;
  DateTime get tarih => DateTime.fromMillisecondsSinceEpoch(zaman);

  bool get goruldu => _veri['seen'] == true;
  bool get geriAlindi => _veri['recalled'] == true;

  /// Telefonda sırada bekliyor; sunucuya henüz ulaşmadı.
  bool get gonderiliyor => belge.metadata.hasPendingWrites;

  /// "Benim için sil" denmiş.
  bool get bendenSilindi =>
      (_veri['deletedFor'] as List?)?.contains(_benim) ?? false;

  MesajTuru get tur => switch (_veri['messageType']) {
    'image' when fotograf != null => MesajTuru.fotograf,
    'teklif' when ilan != null => MesajTuru.ilan,
    'kayipEsyaAdmin' => MesajTuru.kayipKarti,
    _ => MesajTuru.metin,
  };

  String get metin {
    final m = _veri['message']?.toString() ?? '';
    return m == yazisizIlan && _veri['messageType'] == 'teklif' ? '' : m;
  }

  String? get fotograf => _dolu(_veri['imageUrl']);

  /// Fotoğrafın en / boy oranı; eski mesajlarda yoktur.
  double? get fotografOrani {
    final o = (_veri['resimOrani'] as num?)?.toDouble();
    return o != null && o.isFinite && o > 0 ? o : null;
  }

  PostTeklif? get ilan => switch (_veri['postTeklif']) {
    final Map<Object?, Object?> m => PostTeklif.fromMap(m),
    _ => null,
  };

  YanitBilgisi? get yanit => switch (_veri['replyTo']) {
    final Map<Object?, Object?> m => YanitBilgisi.fromMap(m),
    _ => null,
  };

  // Kayıp eşya kartı (Kampüs destek hesabından)
  String get kartIlani => _dolu(_veri['postId']) ?? '';
  String get kartAciklamasi => _dolu(_veri['aciklama']) ?? '';
  String? get kartResmi => _dolu(_veri['resimUrl']);

  /// Kişi → tepki.
  Map<String, String> get tepkiler => switch (_veri['reactions']) {
    final Map<Object?, Object?> m => {
      for (final e in m.entries) '${e.key}': ?_dolu(e.value),
    },
    _ => const {},
  };

  String? get tepkim => tepkiler[_benim];

  /// Mesajın tek satırlık hâli: yanıt kutusu ve mesaj listesi önizlemesi.
  String get ozet {
    if (geriAlindi) return 'Bu mesaj geri alındı';
    return switch (tur) {
      MesajTuru.fotograf => 'Fotoğraf',
      MesajTuru.ilan => '${ilan!.rozet}: ${ilan!.baslik}',
      MesajTuru.kayipKarti => 'Kayıp eşya bildirimi',
      MesajTuru.metin => metin,
    };
  }

  /// Bu mesaja yanıt verilirken saklanan alıntı.
  YanitBilgisi alinti(String ad) => YanitBilgisi(
    gonderen: gonderen,
    ad: ad,
    metin: tur == MesajTuru.fotograf ? '' : ozet,
    fotograf: fotograf,
    fotografMi: tur == MesajTuru.fotograf,
  );
}
