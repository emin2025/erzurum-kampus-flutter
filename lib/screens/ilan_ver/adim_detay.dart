part of '../NewPostScreenState.dart';

// 3. adım: üniversite, hedef kitle, konum, fiyat, açıklama ve etiketler.

class _AdimDetay extends StatelessWidget {
  const _AdimDetay({required this.state});
  final _NewPostScreenState state;

  /// Türüne göre bir kez gösterilen, kapatılabilir güven ipucu.
  Widget? _guvenIpucu() {
    final s = state;
    final (anahtar, ton, ikon, baslik, mesaj) = switch (s._postType) {
      PostTypeEnum.ikinciEl => (
        'ipucu_guvenli_alisveris',
        KampusTon.bilgi,
        Icons.shield_rounded,
        'Güvenli alışveriş için',
        'Buluşmayı kampüs gibi kalabalık bir yerde yap; eşyayı ödemeyi aldıktan '
            'sonra teslim et.',
      ),
      PostTypeEnum.bagis => (
        'ipucu_bagis_teslim',
        KampusTon.basari,
        Icons.handshake_rounded,
        'Teslim ederken',
        'Eşyayı kampüste, kalabalık bir yerde elden teslim etmek en rahatı.',
      ),
      PostTypeEnum.kayipEsya =>
        s._kayipTuru == KayipTuru.kaybettim
            ? (
                'ipucu_kayip_arama',
                KampusTon.ipucu,
                Icons.travel_explore_rounded,
                'Aramaya devam',
                'Kampüs güvenliğine ve kayıp eşya bürosuna da sormayı unutma.',
              )
            : (
                'ipucu_kayip_teslim',
                KampusTon.bilgi,
                Icons.handshake_rounded,
                'Teslim ederken',
                'Sahibinden eşyayı tarif etmesini iste. Kimlik ve kartları '
                    'kampüs güvenliğine de bırakabilirsin.',
              ),
    };
    if (KapatilanIpuclari.durum(anahtar) == true) return null;
    return KampusIpucu(
      key: ValueKey(anahtar),
      hatirlaAnahtari: anahtar,
      ton: ton,
      ikon: ikon,
      yogun: true,
      baslik: baslik,
      mesaj: mesaj,
      onKapat: () => s._guncelle(() {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final ipucu = _guvenIpucu();

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _AdimBasligi('Detaylar', 'Son adım, az kaldı.'),
          if (ipucu != null) ...[ipucu, const SizedBox(height: 14)],
          _Bolum(
            baslik: 'Bilgiler',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (s._postType == PostTypeEnum.ikinciEl) ...[
                  KeyedSubtree(
                    key: s._fiyatKey,
                    child: _Alan(
                      ctrl: s._fiyatCtrl,
                      ipucu: 'Fiyat (₺)',
                      ikon: Icons.currency_lira_rounded,
                      klavye: TextInputType.number,
                      suzgecler: const [BinlikAyiriciFormatter()],
                      vurgu: const Color(0xFF10B981),
                      hata: s._fiyatHata,
                      yardim:
                          'Benzer ilanlara göz atıp makul bir fiyat belirlemek '
                          'hızlı satışın sırrı.',
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                KeyedSubtree(
                  key: s._aciklamaKey,
                  child: _Alan(
                    ctrl: s._aciklamaCtrl,
                    ipucu: s._aciklamaIpucu,
                    ikon: Icons.notes_rounded,
                    harf: TextCapitalization.sentences,
                    hata: s._aciklamaHata,
                    satir: 4,
                    enFazla: IlanKurallari.aciklamaEnFazla,
                  ),
                ),
                const SizedBox(height: 12),
                _Alan(
                  ctrl: s._etiketCtrl,
                  ipucu: 'Etiketler (ör. samsung, laptop)',
                  ikon: Icons.local_offer_outlined,
                  vurgu: const Color(0xFF8B5CF6),
                  sonraki: TextInputAction.done,
                ),
                _EtiketOnizleme(ctrl: s._etiketCtrl),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _Bolum(
            baslik: s._konumBasligi,
            child: _KonumBolumu(state: s),
          ),
          const SizedBox(height: 14),
          _Bolum(
            baslik: 'Üniversite',
            child: Row(
              children: [
                for (final (deger, kisa) in _universiteler) ...[
                  if (deger != _universiteler.first.$1)
                    const SizedBox(width: 8),
                  Expanded(
                    child: _Secenek(
                      etiket: kisa,
                      ses: deger == _universiteler.last.$1
                          ? 'İki üniversite de'
                          : deger,
                      ortala: true,
                      secili: s._university == deger,
                      onTap: () =>
                          s._formuGuncelle(() => s._university = deger),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          _Bolum(
            baslik: 'Kimler için?',
            child: Row(
              children: [
                for (final (i, k) in FilterData.hedefKitleler.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _Secenek(
                      etiket: i == 0 ? k : 'Öğrenciler',
                      ses: k,
                      ortala: true,
                      ikon: i == 0
                          ? Icons.groups_rounded
                          : Icons.school_rounded,
                      secili: s._audience == k,
                      onTap: () => s._formuGuncelle(() => s._audience = k),
                    ),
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

/// Yazılan etiketlerin kaydedileceği hâli: "#samsung #laptop"
class _EtiketOnizleme extends StatelessWidget {
  const _EtiketOnizleme({required this.ctrl});
  final TextEditingController ctrl;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: ctrl,
      builder: (context, deger, _) {
        final etiketler = IlanKurallari.etiketleriAyikla(deger.text);
        if (etiketler.isEmpty) {
          return const _Yardim(
            'İsteğe bağlı. Virgülle ayırarak en fazla '
            '${IlanKurallari.etiketEnFazla} etiket ekleyebilirsin.',
          );
        }
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in etiketler)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: context.kcVurguZemin,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '#$e',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: context.kcVurgu,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Konum — üstte zorunlu yazı ve sık kullanılan yerler, altta harita (isteğe
//  bağlı)
// ─────────────────────────────────────────────────────────────────────────────

/// Sık kullanılan yerler: yalnızca konum yazısını doldurur.
const _sikYerler = [
  ('ETÜ Kampüs', 'ETÜ Ana Kampüs', 'Erzurum Teknik Üniversitesi'),
  ('ETÜ Kütüphane', 'ETÜ Kütüphane', 'Erzurum Teknik Üniversitesi'),
  ('ETÜ Yemekhane', 'ETÜ Yemekhane', 'Erzurum Teknik Üniversitesi'),
  ('ATA Kampüs', 'Atatürk Üniversitesi Kampüsü', 'Atatürk Üniversitesi'),
  ('ATA Kütüphane', 'ATA Üni. Kütüphane', 'Atatürk Üniversitesi'),
  ('Şehir Merkezi', 'Erzurum Şehir Merkezi', ''),
];

class _KonumBolumu extends StatelessWidget {
  const _KonumBolumu({required this.state});
  final _NewPostScreenState state;

  String get _haritaIpucu => switch (state._kayipTuru) {
    KayipTuru.kaybettim =>
      'Nerede aradığını gösterirsen eşyayı bulan kişi seni hemen anlar.',
    KayipTuru.buldum =>
      'Yeri işaretlersen eşyanın sahibi çok daha kolay bulur.',
    _ => 'Yeri işaretlersen eşyayı arayan kişi çok daha kolay bulur.',
  };

  @override
  Widget build(BuildContext context) {
    final s = state;
    final kayip = s._kayip;
    final vurgu = kayip ? const Color(0xFFD97706) : const Color(0xFF6366F1);
    // Seçilen üniversitenin yerleri öne alınır.
    final yerler = [
      ..._sikYerler.where((y) => y.$3 == s._university),
      ..._sikYerler.where((y) => y.$3 != s._university),
    ];
    final isaretli = s._konumLat != null && s._konumLng != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KeyedSubtree(
          key: s._konumKey,
          child: _Alan(
            ctrl: s._konumCtrl,
            ipucu: s._konumIpucu,
            ikon: Icons.location_on_outlined,
            harf: TextCapitalization.sentences,
            suzgecler: [
              LengthLimitingTextInputFormatter(IlanKurallari.konumEnFazla),
            ],
            vurgu: vurgu,
            hata: s._konumHata,
            sonraki: TextInputAction.done,
          ),
        ),
        const SizedBox(height: 10),
        _KartKenarinaDek(
          yukseklik: MediaQuery.textScalerOf(context).scale(13) + 29,
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: s._konumCtrl,
            builder: (_, deger, _) => ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: _bolumBoslugu),
              itemCount: yerler.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final (kisa, tam, _) = yerler[i];
                return _Secenek(
                  etiket: kisa,
                  ses: tam,
                  secili: deger.text == tam,
                  seciliRenk: vurgu,
                  onTap: () => s._konumCtrl.value = TextEditingValue(
                    text: tam,
                    selection: TextSelection.collapsed(offset: tam.length),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Haritada işaretle',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: context.rAlt,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          kayip ? _haritaIpucu : 'İstersen buluşma yerini de gösterebilirsin.',
          style: TextStyle(fontSize: 12.5, height: 1.4, color: context.rAlt),
        ),
        const SizedBox(height: 12),
        if (isaretli)
          _HaritaOnizleme(state: s)
        else
          _haritaDugmeleri(context, vurgu),
      ],
    );
  }

  Widget _haritaDugmeleri(BuildContext context, Color vurgu) {
    final s = state;
    final konumum = _HaritaDugmesi(
      ikon: Icons.my_location_rounded,
      etiket: s._gpsLoading ? 'Alınıyor…' : 'Konumumu Al',
      renk: vurgu,
      bekliyor: s._gpsLoading,
      onTap: s._konumumuAl,
    );
    final harita = _HaritaDugmesi(
      ikon: Icons.map_rounded,
      etiket: 'Haritadan Seç',
      renk: vurgu,
      dolu: true,
      onTap: s._haritayiAc,
    );
    // Yazı büyütüldüyse yan yana sığmaz.
    return MediaQuery.textScalerOf(context).scale(1) > 1.2
        ? Column(children: [harita, const SizedBox(height: 8), konumum])
        : Row(
            children: [
              Expanded(child: konumum),
              const SizedBox(width: 8),
              Expanded(child: harita),
            ],
          );
  }
}

class _HaritaDugmesi extends StatelessWidget {
  const _HaritaDugmesi({
    required this.ikon,
    required this.etiket,
    required this.renk,
    required this.onTap,
    this.dolu = false,
    this.bekliyor = false,
  });

  final IconData ikon;
  final String etiket;
  final Color renk;
  final VoidCallback onTap;
  final bool dolu;
  final bool bekliyor;

  @override
  Widget build(BuildContext context) {
    final yazi = dolu ? Colors.white : context.rIkon(renk);
    return Semantics(
      button: true,
      child: _Basilabilir(
        onTap: bekliyor ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: dolu ? renk : context.rAlan,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: dolu ? Colors.transparent : context.rCizgi,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (bekliyor)
                SizedBox.square(
                  dimension: 15,
                  child: CircularProgressIndicator(strokeWidth: 2, color: yazi),
                )
              else
                Icon(ikon, size: 17, color: yazi),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  etiket,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: yazi,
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

/// İşaretlenen yerin küçük haritası: doğru yer mi diye bakılır, dokununca
/// değiştirilir.
class _HaritaOnizleme extends StatelessWidget {
  const _HaritaOnizleme({required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final yer = LatLng(s._konumLat!, s._konumLng!);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 150,
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: FlutterMap(
                // Yer değişince harita yeni noktadan başlasın.
                key: ValueKey(yer),
                options: MapOptions(
                  initialCenter: yer,
                  initialZoom: 15.5,
                  backgroundColor: context.rAlan,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none,
                  ),
                ),
                children: const [HaritaKatmani()],
              ),
            ),
            IgnorePointer(
              child: Center(
                child: FractionalTranslation(
                  translation: const Offset(0, -0.5),
                  child: HaritaPini(gecis: haritaGecisi(kayipEsya: s._kayip)),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: 'İşaretli yeri değiştir',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: s._haritayiAc,
              ),
            ),
            const Positioned(left: 0, bottom: 0, child: HaritaKaynagi()),
            Positioned(
              right: 8,
              top: 8,
              child: HaritaDugmesi(
                ikon: Icons.close_rounded,
                ipucu: 'İşareti kaldır',
                onTap: s._konumuTemizle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
