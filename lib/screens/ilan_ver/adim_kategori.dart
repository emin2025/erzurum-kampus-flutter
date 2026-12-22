part of '../NewPostScreenState.dart';

// 2. adım: kategori, alt kategori ve kart fotoğraflarının gizlenmesi.

class _AdimKategori extends StatelessWidget {
  const _AdimKategori({required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final kategoriler = s._kategoriler.keys.toList();
    final altlar = s._altKategoriler;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _AdimBasligi('Kategori', 'İlanın hangi kategoriye ait?'),
          if (s._kategoriOtomatik && s._category != null) ...[
            KampusIpucu(
              ton: KampusTon.sihir,
              yogun: true,
              baslik: 'Kategoriyi senin için seçtik',
              mesaj: s._otomatikKategoriMesaji,
            ),
            const SizedBox(height: 14),
          ],
          GridView.builder(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              // Yazı büyütülünce iki satıra çıkan adlar da sığsın.
              mainAxisExtent:
                  76 + MediaQuery.textScalerOf(context).scale(13.5) * 2.6,
            ),
            itemCount: kategoriler.length,
            itemBuilder: (_, i) => _KategoriKarti(ad: kategoriler[i], state: s),
          ),
          if (s._category != null && altlar.length > 1) ...[
            SizedBox(key: s._altKategoriKey, height: 24),
            Text.rich(
              TextSpan(
                text: 'Alt kategori',
                children: [
                  TextSpan(
                    text: '  opsiyonel',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                      color: context.rSilik,
                    ),
                  ),
                ],
              ),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: context.rBaslik,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final alt in altlar)
                  _Secenek(
                    etiket: alt,
                    secili: s._subCategory == alt,
                    onTap: () => s._altKategoriSec(alt),
                  ),
              ],
            ),
          ],
          if (s._kartGizleniyor) ...[
            const SizedBox(height: 18),
            _KartGizlemeBolumu(state: s),
          ] else if (s._ogrenciKartiSecili) ...[
            const SizedBox(height: 18),
            const KampusIpucu(
              key: ValueKey('ipucu_ogrenci_karti'),
              ton: KampusTon.bilgi,
              ikon: Icons.school_rounded,
              yogun: true,
              baslik: 'Öğrenci kartı olduğu gibi paylaşılır',
              mesaj:
                  'Üzerinde T.C. kimlik no ya da kart numarası görünüyorsa '
                  'yalnızca o satırı gizleriz.',
            ),
          ],
        ],
      ),
    );
  }
}

class _KategoriKarti extends StatelessWidget {
  const _KategoriKarti({required this.ad, required this.state});
  final String ad;
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final secili = state._category == ad;
    final (ikon, renk) = _kategoriGorunumu(ad);
    // Beyaz yazı sarı ve yeşilin üstünde de okunabilsin diye bir ton koyusu.
    final dolgu = Color.lerp(renk, Colors.black, 0.2)!;
    return Semantics(
      button: true,
      selected: secili,
      child: _Basilabilir(
        olcek: 0.98,
        onTap: () => state._kategoriSec(ad),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: secili ? dolgu : context.rKart,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: secili ? Colors.transparent : context.rCizgi,
              width: 1.5,
            ),
            boxShadow: secili && !context.isDark
                ? [
                    BoxShadow(
                      color: renk.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: secili
                          ? Colors.white.withValues(alpha: 0.22)
                          : context.rIkonZemini(renk),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      ikon,
                      size: 20,
                      color: secili ? Colors.white : context.rIkon(renk),
                    ),
                  ),
                  const Spacer(),
                  if (secili)
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: Colors.white,
                    ),
                ],
              ),
              Text(
                ad,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: secili ? Colors.white : context.rBaslik,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kimlik / banka kartı / ehliyet ilanında: gizlemenin durumu, ilanda nasıl
/// görüneceğinin küçük önizlemesi ve (varsa) video / eski fotoğraf uyarıları.
class _KartGizlemeBolumu extends StatelessWidget {
  const _KartGizlemeBolumu({required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final yeniler = [
      for (final m in s._medya)
        if (m.resim && m.dosya != null) s._gizleme[m.dosya!.path],
    ];
    final isler = yeniler.nonNulls.toList();
    final suruyor = isler.any((i) => !i.bitti);
    final hatali = isler.any((i) => i.bitti && i.sonuc == null);
    final isimAcik = isler.any((i) => i.gorunen?.isimAcik ?? false);
    final eskiFotografVar = s._medya.any((m) => m.resim && m.url != null);
    final ogrenciNotu = s._subCategory == null
        ? ' Öğrenci kartıysa "Öğrenci Kartı"nı seçmen yeterli; fotoğraf olduğu '
              'gibi kalır.'
        : '';

    final Widget durum;
    if (yeniler.isEmpty) {
      durum = KampusIpucu(
        key: const ValueKey('kart_gizleme_bos'),
        ton: KampusTon.bilgi,
        ikon: Icons.shield_rounded,
        yogun: true,
        baslik: 'Kart bilgileri güvende',
        mesaj:
            'Eklediğin fotoğraflarda yalnızca isim okunur kalır; numara ve '
            'diğer bilgiler bulanıklaşır.$ogrenciNotu',
      );
    } else if (hatali && !suruyor) {
      durum = KampusIpucu(
        key: const ValueKey('kart_gizleme_hata'),
        ton: KampusTon.uyari,
        ikon: Icons.shield_outlined,
        yogun: true,
        baslik: 'Bir fotoğrafı gizleyemedik',
        mesaj: 'Güvenlik için o fotoğrafı bilgileri gizlenmeden yayınlamayız.',
        aksiyonlar: [
          KampusIpucuAksiyonu(
            etiket: 'Tekrar Dene',
            ikon: Icons.refresh_rounded,
            vurgulu: true,
            onTap: s._gizlemeyiYenidenDene,
          ),
        ],
      );
    } else if (suruyor || isler.length < yeniler.length) {
      durum = const KampusIpucu(
        key: ValueKey('kart_gizleme_suruyor'),
        ton: KampusTon.bilgi,
        yukleniyor: true,
        yogun: true,
        baslik: 'Kart bilgilerini gizliyoruz',
        mesaj:
            'Numara, doğum tarihi gibi bilgiler birkaç saniye içinde '
            'bulanıklaşacak.',
      );
    } else {
      durum = KampusIpucu(
        key: ValueKey('kart_gizleme_tamam_$isimAcik'),
        ton: KampusTon.basari,
        ikon: Icons.shield_rounded,
        yogun: true,
        baslik: 'Kart bilgilerini gizledik',
        mesaj:
            (isimAcik
                ? 'İlanda yalnızca isim okunur; numara, doğum tarihi ve diğer '
                      'her şey bulanık.'
                : 'Fotoğrafı bulanıklaştırdık; numara ve kişisel bilgiler '
                      'okunmuyor.') +
            ogrenciNotu,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        durum,
        if (yeniler.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: yeniler.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _GizliKucukResim(
                sonuc: yeniler[i]?.gorunen,
                bekliyor: !(yeniler[i]?.bitti ?? false),
              ),
            ),
          ),
        ],
        if (s._videoSayisi > 0) ...[
          const SizedBox(height: 12),
          KampusIpucu(
            key: const ValueKey('kart_gizleme_video'),
            ton: KampusTon.uyari,
            ikon: Icons.videocam_off_rounded,
            yogun: true,
            baslik: 'Kart ilanlarında video paylaşılmaz',
            mesaj:
                'Videodaki bilgileri gizleyemediğimiz için videoyu kaldırman '
                'gerekiyor.',
            aksiyonlar: [
              KampusIpucuAksiyonu(
                etiket: s._videoSayisi > 1
                    ? 'Videoları Kaldır'
                    : 'Videoyu Kaldır',
                vurgulu: true,
                onTap: s._videolariKaldir,
              ),
            ],
          ),
        ],
        if (eskiFotografVar) ...[
          const SizedBox(height: 12),
          const KampusIpucu(
            key: ValueKey('kart_gizleme_eski'),
            ton: KampusTon.bilgi,
            ikon: Icons.history_rounded,
            yogun: true,
            baslik: 'Önceden yüklenen fotoğraflar değişmez',
            mesaj:
                'Kart bilgisi görünen eski bir fotoğraf varsa silip yeniden '
                'eklersen bilgileri gizleriz.',
          ),
        ],
      ],
    );
  }
}

/// Gizlenmiş fotoğrafın küçük önizlemesi; dokununca büyük açılır.
class _GizliKucukResim extends StatelessWidget {
  const _GizliKucukResim({required this.sonuc, required this.bekliyor});

  final GizlemeSonucu? sonuc;
  final bool bekliyor;

  @override
  Widget build(BuildContext context) {
    final dosya = sonuc?.dosya;
    final gizli = sonuc?.degisti ?? false;
    final kutu = ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox.square(
        dimension: 76,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (dosya != null)
              Image.file(
                dosya,
                fit: BoxFit.cover,
                cacheWidth: 228,
                gaplessPlayback: true,
              )
            else
              ColoredBox(color: context.rCizgi),
            if (bekliyor)
              const ColoredBox(
                color: Color(0x661E1B4B),
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                ),
              )
            else if (gizli)
              Positioned(
                right: 5,
                bottom: 5,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF10B981), Color(0xFF0EA5E9)],
                    ),
                  ),
                  child: const Icon(
                    Icons.shield_rounded,
                    size: 13,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (dosya == null || bekliyor) return kutu;
    return Semantics(
      button: true,
      label: 'Gizlenmiş fotoğrafı büyüt',
      child: _Basilabilir(
        onTap: () => _fotografiBuyut(context, dosya: dosya, gizlendi: gizli),
        child: kutu,
      ),
    );
  }
}
