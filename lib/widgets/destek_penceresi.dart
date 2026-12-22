import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/app_buttons.dart';
import 'package:erzurum_kampus/widgets/app_text_field.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// "Yardım ve Destek": öneri, hata bildirimi ve sorular ekibe buradan yazılır.
class DestekPenceresi extends StatefulWidget {
  const DestekPenceresi({super.key, this.db, this.uid});

  final FirebaseFirestore? db;
  final String? uid;

  static Future<void> ac(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true, // klavye açılınca yukarı çıkabilsin
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const DestekPenceresi(),
      );

  @override
  State<DestekPenceresi> createState() => _DestekPenceresiState();
}

class _DestekPenceresiState extends State<DestekPenceresi> {
  static const _konular = [
    (deger: 'Öneri', etiket: 'Öneri', ikon: Icons.lightbulb_outline_rounded),
    (deger: 'Hata Bildirimi', etiket: 'Hata bildirimi', ikon: Icons.bug_report_outlined),
    (deger: 'Şikayet', etiket: 'Şikâyet', ikon: Icons.flag_outlined),
    (deger: 'Soru', etiket: 'Soru', ikon: Icons.help_outline_rounded),
    (deger: 'Diğer', etiket: 'Diğer', ikon: Icons.more_horiz_rounded),
  ];

  /// Pencere yanlışlıkla kapanırsa yazılanlar kaybolmasın: gönderilene kadar
  /// uygulama açık olduğu sürece saklanır.
  static ({String konu, String metin}) _taslak = (konu: 'Öneri', metin: '');

  late final _metin = TextEditingController(text: _taslak.metin);
  late String _konu = _taslak.konu;
  final _form = GlobalKey<FormState>();
  bool _gonderiliyor = false;

  @override
  void dispose() {
    _taslak = (konu: _konu, metin: _metin.text);
    _metin.dispose();
    super.dispose();
  }

  Future<void> _gonder() async {
    FocusScope.of(context).unfocus();
    if (_gonderiliyor || !_form.currentState!.validate()) return;
    final uid = widget.uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    setState(() => _gonderiliyor = true);
    try {
      final ulasti = await DostcaHata.yaz(
        (widget.db ?? FirebaseFirestore.instance).collection('SupportRequests').add({
          'userId': uid,
          'kategori': _konu,
          'mesaj': _metin.text.trim(),
          'platform': defaultTargetPlatform.name,
          'tarih': FieldValue.serverTimestamp(),
          'durum': 'Bekliyor',
        }),
      );
      KampusToast.basari(
        'Mesajın bize ulaştı',
        mesaj: ulasti
            ? 'Yazdığın için teşekkürler, en kısa sürede bakacağız.'
            : 'Bağlantın yavaş; mesajın internet gelince iletilecek.',
        ikon: Icons.mark_email_read_rounded,
      );
      _metin.clear();
      _konu = 'Öneri';
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Destek mesajı gönderilemedi: $e');
      KampusToast.hata(
        'Mesajın gönderilemedi',
        mesaj: '${DostcaHata.metin(e)} Yazdıkların yerinde duruyor.',
      );
      if (mounted) setState(() => _gonderiliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: context.kcSurf,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.kcBord,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: context.kcVurguZemin,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(Icons.support_agent_rounded,
                            color: context.kcVurgu, size: 26),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bize yaz',
                              style: TextStyle(
                                fontSize: 19,
                                letterSpacing: -0.3,
                                fontWeight: FontWeight.w800,
                                color: context.kcText,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Her mesajı ekibimiz okur.',
                              style: TextStyle(fontSize: 13.5, color: context.kcSub),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const FormBasligi('Konu'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in _konular)
                        _KonuCipi(
                          etiket: k.etiket,
                          ikon: k.ikon,
                          secili: _konu == k.deger,
                          onTap: _gonderiliyor
                              ? null
                              : () => setState(() => _konu = k.deger),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  AppTextField(
                    controller: _metin,
                    hint: _konu == 'Hata Bildirimi'
                        ? 'Ne yaparken oldu, ekranda ne gördün?'
                        : 'Aklındakini yaz',
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 4,
                    maxLines: 8,
                    maxLength: 1000,
                    showCounter: true,
                    enabled: !_gonderiliyor,
                    validator: (v) => (v ?? '').trim().length < 5
                        ? 'Birkaç kelimeyle anlatır mısın?'
                        : null,
                  ),
                  const SizedBox(height: 18),
                  PrimaryButton(
                    label: 'Gönder',
                    icon: Icons.send_rounded,
                    isLoading: _gonderiliyor,
                    onPressed: _gonder,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KonuCipi extends StatelessWidget {
  const _KonuCipi({
    required this.etiket,
    required this.ikon,
    required this.secili,
    required this.onTap,
  });

  final String etiket;
  final IconData ikon;
  final bool secili;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final renk = secili ? Colors.white : context.kcSub;
    return Semantics(
      button: true,
      selected: secili,
      label: etiket,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: secili ? const Color(0xFF4F46E5) : context.kcAlan,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ikon, size: 16, color: renk),
              const SizedBox(width: 6),
              Text(
                etiket,
                style: TextStyle(
                  fontSize: 13.5,
                  color: renk,
                  fontWeight: secili ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
