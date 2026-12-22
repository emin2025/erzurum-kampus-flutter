import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bulut deposunun yerine geçer; istenen dosyada takılır ya da hata verir.
class SahteDepo extends Fake implements FirebaseStorage {
  final Map<String, SettableMetadata?> dosyalar = {};
  final List<String> baslayanlar = [];
  final List<_Gorev> _bekleyenler = [];

  /// Başlamış ama bitmemiş yükleme sayısı.
  int get bekleyen => _bekleyenler.length;

  /// Kaçıncı yükleme (0'dan) hata versin?
  int? hataSirasi;

  /// Yüklemeler kendiliğinden bitmez; iptal edilene kadar bekler.
  bool takil = false;

  @override
  Reference ref([String? path]) => _Ref(this, path!);

  @override
  Reference refFromURL(String url) =>
      _Ref(this, url.substring('https://depo/'.length));
}

class _Ref extends Fake implements Reference {
  _Ref(this.depo, this.yol);
  final SahteDepo depo;
  final String yol;

  UploadTask _baslat(int boyut, SettableMetadata? bilgi) {
    final sira = depo.baslayanlar.length;
    depo.baslayanlar.add(yol);
    final gorev = _Gorev(this, boyut);
    if (depo.takil) {
      depo._bekleyenler.add(gorev);
    } else {
      scheduleMicrotask(() {
        // Bu arada iptal edilen yüklemenin dosyası depoya yazılmaz.
        if (gorev._sonuc.isCompleted) return;
        if (sira == depo.hataSirasi) {
          return gorev.dusur(
            FirebaseException(plugin: 'storage', code: 'quota-exceeded'),
          );
        }
        depo.dosyalar[yol] = bilgi;
        gorev.bitir();
      });
    }
    return gorev;
  }

  @override
  UploadTask putFile(File file, [SettableMetadata? metadata]) =>
      _baslat(file.lengthSync(), metadata);

  @override
  UploadTask putData(Uint8List data, [SettableMetadata? metadata]) =>
      _baslat(data.length, metadata);

  @override
  Future<String> getDownloadURL() async => 'https://depo/$yol';

  @override
  Future<void> delete() async {
    if (!depo.dosyalar.containsKey(yol)) {
      throw FirebaseException(plugin: 'storage', code: 'object-not-found');
    }
    depo.dosyalar.remove(yol);
  }
}

class _Gorev extends Fake implements UploadTask {
  _Gorev(this.ref, this.boyut);
  final _Ref ref;
  final int boyut;
  final _sonuc = Completer<TaskSnapshot>();
  final _olaylar = StreamController<TaskSnapshot>.broadcast();

  void bitir() {
    if (!_sonuc.isCompleted) _sonuc.complete(_Kare(ref, boyut));
  }

  void dusur(Object hata) {
    if (!_sonuc.isCompleted) _sonuc.completeError(hata);
  }

  @override
  Future<bool> cancel() async {
    dusur(FirebaseException(plugin: 'storage', code: 'canceled'));
    return true;
  }

  @override
  Stream<TaskSnapshot> get snapshotEvents => _olaylar.stream;

  @override
  Future<S> then<S>(
    FutureOr<S> Function(TaskSnapshot) onValue, {
    Function? onError,
  }) => _sonuc.future.then(onValue, onError: onError);

  @override
  Future<TaskSnapshot> catchError(
    Function onError, {
    bool Function(Object)? test,
  }) => _sonuc.future.catchError(onError, test: test);

  @override
  Future<TaskSnapshot> whenComplete(FutureOr<void> Function() action) =>
      _sonuc.future.whenComplete(action);
}

class _Kare extends Fake implements TaskSnapshot {
  _Kare(this.ref, this.bytesTransferred);
  @override
  final Reference ref;
  @override
  final int bytesTransferred;
}
