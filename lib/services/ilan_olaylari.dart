import 'dart:async';

/// Bir ilanda olan değişiklik.
///
/// Akış sayfalandığı için eski sayfalar canlı dinlenmez; ilanı silen,
/// düzenleyen ya da durumunu değiştiren ekran olayı yayınlar, ilanı
/// gösteren listeler kendini günceller.
sealed class IlanOlayi {
  const IlanOlayi(this.postId);
  final String postId;
}

/// İlan silindi.
final class IlanSilindi extends IlanOlayi {
  const IlanSilindi(super.postId);
}

/// İlan değişti. [durum] verilmişse yalnızca durumu değişti; verilmemişse
/// içeriği düzenlendi ve yeniden okunmalı.
final class IlanDegisti extends IlanOlayi {
  const IlanDegisti(super.postId, {this.durum});
  final String? durum;
}

abstract final class IlanOlaylari {
  static final StreamController<IlanOlayi> _akis =
      StreamController<IlanOlayi>.broadcast();

  static Stream<IlanOlayi> get akis => _akis.stream;

  static void yayinla(IlanOlayi olay) => _akis.add(olay);
}
