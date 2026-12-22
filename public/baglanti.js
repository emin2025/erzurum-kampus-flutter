// Paylaşılan ilan ve not bağlantıları.
//
// Uygulama yüklüyse telefon bağlantıyı zaten doğrudan uygulamada açar; bu sayfa
// yalnızca uygulama yoksa ya da bağlantı bir uygulamanın kendi tarayıcısında
// açıldıysa görünür.
(function () {
  'use strict';

  var PLAY = 'https://play.google.com/store/apps/details?id=com.extrour.etukampus';
  var APPLE = 'https://apps.apple.com/app/id6769484142';
  var PAKET = 'com.extrour.etukampus';
  var SEMA = 'com.extrour.erzurumkampus';

  var tur = document.documentElement.getAttribute('data-tur');
  var alan = tur === 'note' ? 'noteId' : 'postId';
  var id = tur ? (new URLSearchParams(location.search).get(alan) || '').trim() : '';
  var sorgu = tur + '?' + alan + '=' + encodeURIComponent(id);

  var ua = navigator.userAgent || '';
  var android = /android/i.test(ua);
  // iPad'in tarayıcısı kendini Mac olarak tanıtır.
  var ios = /iphone|ipad|ipod/i.test(ua) ||
      (/macintosh/i.test(ua) && navigator.maxTouchPoints > 1);
  var gomuluTarayici = /; wv\)|instagram|fban|fbav|line\//i.test(ua);

  function bul(ad) { return document.getElementById(ad); }

  var ac = bul('ac');
  var play = bul('play');
  var apple = bul('apple');
  play.href = PLAY;
  apple.href = APPLE;
  if (android) apple.hidden = true;
  if (ios) play.hidden = true;

  if (!tur) return; // ana sayfa ve 404: yalnızca mağaza düğmeleri

  if (!id) {
    bul('baslik').textContent = 'Bağlantı eksik görünüyor';
    bul('aciklama').textContent =
        'Bağlantının tamamını kopyaladığından emin ol ya da uygulamada arayarak bul.';
    return;
  }

  if (android) {
    var niyet = 'intent://' + location.host + '/' + sorgu +
        '#Intent;scheme=https;action=android.intent.action.VIEW' +
        ';category=android.intent.category.BROWSABLE;package=' + PAKET +
        ';S.browser_fallback_url=' + encodeURIComponent(PLAY) + ';end';
    ac.href = niyet;
    ac.hidden = false;
    // Uygulama yüklüyse açılır, değilse Google Play'e gider. Uygulama içi
    // tarayıcılar bu adresi tanımayıp hata sayfası gösterdiği için orada
    // kullanıcının dokunması beklenir.
    if (!gomuluTarayici) location.replace(niyet);
    return;
  }

  if (ios) {
    ac.href = SEMA + '://' + sorgu;
    ac.hidden = false;
    // Safari'nin kendi "Aç / Yükle" şeridi.
    var serit = document.createElement('meta');
    serit.name = 'apple-itunes-app';
    serit.content = 'app-id=6769484142, app-argument=' + location.href;
    document.head.appendChild(serit);
    return;
  }

  bul('dipnot').hidden = false;
})();
