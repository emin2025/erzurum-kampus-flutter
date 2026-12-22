import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Formu denetler; eksik alan varsa ilkini ekrana getirir ve `false` döner.
/// (Hatalı alan ekran dışında kaldığında düğme çalışmıyor sanılıyordu.)
///
/// Formun alanları tembel listede (ListView) durmamalı: ekrandan kayan alan
/// bellekten atılır ve hiç denetlenmez.
bool formuDenetle(GlobalKey<FormState> form) {
  final eksikler = form.currentState?.validateGranularly();
  if (eksikler == null) return false;
  if (eksikler.isEmpty) return true;
  HapticFeedback.heavyImpact();
  final alan = eksikler.first.context;
  if (Scrollable.maybeOf(alan) != null) {
    unawaited(
      Scrollable.ensureVisible(
        alan,
        alignment: 0.25,
        duration: MediaQuery.disableAnimationsOf(alan)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      ),
    );
  }
  return false;
}
