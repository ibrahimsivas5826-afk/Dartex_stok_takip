import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'config.dart';

class Kategori {
  final String id;
  String ad;
  Kategori(this.id, this.ad);
}

class Depo {
  final String id;
  String ad;
  Depo(this.id, this.ad);
}

class Urun {
  final String id;
  String ad;
  String kod;
  String kategori; // '' = kategorisiz
  String birim;
  int minstok;
  String aciklama;
  String thumb; // küçük önizleme (base64)
  bool resim; // tam resim var mı
  Map<String, int> stok; // depoId -> adet

  Uint8List? _tb;
  String _tbKaynak = '';

  Urun({
    required this.id,
    required this.ad,
    this.kod = '',
    this.kategori = '',
    this.birim = 'adet',
    this.minstok = 0,
    this.aciklama = '',
    this.thumb = '',
    this.resim = false,
    Map<String, int>? stok,
  }) : stok = stok ?? <String, int>{};

  factory Urun.fromMap(Map<String, dynamic> m) {
    final s = <String, int>{};
    final raw = m['stok'];
    if (raw is Map) {
      raw.forEach((k, v) => s[k.toString()] = (v as num).toInt());
    }
    return Urun(
      id: m['id'] as String,
      ad: (m['ad'] ?? '') as String,
      kod: (m['kod'] ?? '') as String,
      kategori: (m['kategori'] ?? '') as String,
      birim: (m['birim'] ?? 'adet') as String,
      minstok: ((m['minstok'] ?? 0) as num).toInt(),
      aciklama: (m['aciklama'] ?? '') as String,
      thumb: (m['thumb'] ?? '') as String,
      resim: (m['resim'] ?? false) as bool,
      stok: s,
    );
  }

  int get toplam => stok.values.fold(0, (a, b) => a + b);
  int depoda(String depoId) => stok[depoId] ?? 0;

  Uint8List? get thumbBytes {
    if (thumb.isEmpty) return null;
    if (_tb == null || _tbKaynak != thumb) {
      try {
        _tb = base64Decode(thumb);
        _tbKaynak = thumb;
      } catch (_) {
        _tb = null;
      }
    }
    return _tb;
  }
}

class Hareket {
  final String id;
  final String urunId;
  final String tur; // giris | cikis | transfer | silme
  final String urunAd;
  final String kaynakAd;
  final String hedefAd;
  final int miktar;
  final String aciklama;
  final DateTime? zaman;
  final String kullanici;

  Hareket({
    required this.id,
    required this.urunId,
    required this.tur,
    required this.urunAd,
    required this.kaynakAd,
    required this.hedefAd,
    required this.miktar,
    required this.aciklama,
    required this.zaman,
    required this.kullanici,
  });

  factory Hareket.fromMap(Map<String, dynamic> m) => Hareket(
        id: (m['id'] ?? '') as String,
        urunId: (m['urun'] ?? '') as String,
        tur: (m['tur'] ?? '') as String,
        urunAd: (m['urunad'] ?? '') as String,
        kaynakAd: (m['kaynakad'] ?? '') as String,
        hedefAd: (m['hedefad'] ?? '') as String,
        miktar: ((m['miktar'] ?? 0) as num).toInt(),
        aciklama: (m['aciklama'] ?? '') as String,
        zaman: m['zaman'] is DateTime ? m['zaman'] as DateTime : null,
        kullanici: (m['kullanici'] ?? '') as String,
      );
}

final Store store = Store();

int _adSirala(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

class Store extends ChangeNotifier {
  List<Kategori> kategoriler = [];
  List<Depo> depolar = [];
  List<Urun> urunler = [];
  bool yukleniyor = false;
  String? hata;
  int hareketSurum = 0; // hareket listesi eskidiğinde artar
  final Map<String, Uint8List> _resimler = {};

  void temizle() {
    kategoriler = [];
    depolar = [];
    urunler = [];
    hata = null;
    _resimler.clear();
    notifyListeners();
  }

  Future<void> yukle() async {
    yukleniyor = true;
    hata = null;
    notifyListeners();
    try {
      final k = await Api.liste('kategoriler');
      final d = await Api.liste('depolar');
      final u = await Api.liste('urunler');
      kategoriler = k
          .map((m) => Kategori(m['id'] as String, (m['ad'] ?? '') as String))
          .toList()
        ..sort((a, b) => _adSirala(a.ad, b.ad));
      depolar = d
          .map((m) => Depo(m['id'] as String, (m['ad'] ?? '') as String))
          .toList()
        ..sort((a, b) => _adSirala(a.ad, b.ad));
      urunler = u.map(Urun.fromMap).toList()
        ..sort((a, b) => _adSirala(a.ad, b.ad));
    } on ApiHata catch (e) {
      hata = e.mesaj;
    } catch (e) {
      hata = 'Beklenmeyen hata: $e';
    }
    yukleniyor = false;
    notifyListeners();
  }

  // ---------------------------------------------------------------- Bulucular

  Urun? urunBul(String id) {
    for (final u in urunler) {
      if (u.id == id) return u;
    }
    return null;
  }

  Depo? depoBul(String id) {
    for (final d in depolar) {
      if (d.id == id) return d;
    }
    return null;
  }

  String kategoriAd(String id) {
    for (final k in kategoriler) {
      if (k.id == id) return k.ad;
    }
    return '';
  }

  String depoAd(String id) => depoBul(id)?.ad ?? '(silinmiş depo)';

  int depoToplam(String depoId) =>
      urunler.fold(0, (a, u) => a + u.depoda(depoId));
  int depoCesit(String depoId) =>
      urunler.where((u) => u.stok.containsKey(depoId)).length;

  // ------------------------------------------------------------- Kategoriler

  Future<void> kategoriEkle(String ad) async {
    final id = yeniId();
    await Api.toplu([
      Api.yaz('kategoriler', id, {'ad': ad, 'tarih': DateTime.now()})
    ]);
    kategoriler.add(Kategori(id, ad));
    kategoriler.sort((a, b) => _adSirala(a.ad, b.ad));
    notifyListeners();
  }

  Future<void> kategoriAdDegistir(Kategori k, String ad) async {
    await Api.toplu([
      Api.yaz('kategoriler', k.id, {'ad': ad})
    ]);
    k.ad = ad;
    kategoriler.sort((a, b) => _adSirala(a.ad, b.ad));
    notifyListeners();
  }

  Future<void> kategoriSil(Kategori k) async {
    final n = urunler.where((u) => u.kategori == k.id).length;
    if (n > 0) {
      throw ApiHata(
          'Bu kategoride $n ürün var. Önce ürünlerin kategorisini değiştirin.');
    }
    await Api.toplu([Api.sil('kategoriler', k.id)]);
    kategoriler.remove(k);
    notifyListeners();
  }

  // ------------------------------------------------------------------ Depolar

  Future<void> depoEkle(String ad) async {
    final id = yeniId();
    await Api.toplu([
      Api.yaz('depolar', id, {'ad': ad, 'tarih': DateTime.now()})
    ]);
    depolar.add(Depo(id, ad));
    depolar.sort((a, b) => _adSirala(a.ad, b.ad));
    notifyListeners();
  }

  Future<void> depoAdDegistir(Depo d, String ad) async {
    await Api.toplu([
      Api.yaz('depolar', d.id, {'ad': ad})
    ]);
    d.ad = ad;
    depolar.sort((a, b) => _adSirala(a.ad, b.ad));
    notifyListeners();
  }

  Future<void> depoSil(Depo d) async {
    if (urunler.any((u) => u.depoda(d.id) != 0)) {
      throw const ApiHata(
          'Bu depoda hâlâ stok var. Önce ürünleri başka depoya transfer edin.');
    }
    await Api.toplu([Api.sil('depolar', d.id)]);
    depolar.remove(d);
    notifyListeners();
  }

  // ------------------------------------------------------------------ Ürünler

  Map<String, dynamic> _hareketYaz({
    required String tur,
    required Urun u,
    String kaynak = '',
    String hedef = '',
    required int miktar,
    String aciklama = '',
  }) {
    return Api.yaz('hareketler', yeniId(), {
      'tur': tur,
      'urun': u.id,
      'urunad': u.ad,
      'kaynak': kaynak,
      'kaynakad': kaynak.isEmpty ? '' : depoAd(kaynak),
      'hedef': hedef,
      'hedefad': hedef.isEmpty ? '' : depoAd(hedef),
      'miktar': miktar,
      'aciklama': aciklama,
      'zaman': DateTime.now(),
      'kullanici': Api.email,
    });
  }

  /// [u] formdan gelen yeni/güncel kopya. Başarılı olursa listeye işlenir.
  Future<void> urunKaydet(
    Urun u, {
    required bool yeni,
    Map<String, int> baslangic = const {},
    Uint8List? resim,
    Uint8List? kucuk,
    bool resimSil = false,
  }) async {
    final w = <Map<String, dynamic>>[];
    if (resim != null) {
      u.resim = true;
      u.thumb = kucuk != null ? base64Encode(kucuk) : '';
      w.add(Api.yaz('resimler', u.id, {'veri': base64Encode(resim)}));
    } else if (resimSil) {
      u.resim = false;
      u.thumb = '';
      w.add(Api.sil('resimler', u.id));
    }

    final alanlar = <String, dynamic>{
      'ad': u.ad,
      'kod': u.kod,
      'kategori': u.kategori,
      'birim': u.birim,
      'minstok': u.minstok,
      'aciklama': u.aciklama,
      'thumb': u.thumb,
      'resim': u.resim,
    };
    final maske = alanlar.keys.toList();
    if (yeni) {
      alanlar['tarih'] = DateTime.now();
      alanlar['stok'] = baslangic;
      maske.addAll(['tarih', 'stok']);
      u.stok = Map<String, int>.from(baslangic);
    }
    w.insert(0, Api.yaz('urunler', u.id, alanlar, maske: maske));
    if (yeni) {
      baslangic.forEach((depoId, adet) {
        if (adet > 0) {
          w.add(_hareketYaz(
              tur: 'giris',
              u: u,
              hedef: depoId,
              miktar: adet,
              aciklama: 'Başlangıç stoku'));
        }
      });
    }
    await Api.toplu(w);

    if (resim != null) {
      _resimler[u.id] = resim;
    } else if (resimSil) {
      _resimler.remove(u.id);
    }
    final i = urunler.indexWhere((x) => x.id == u.id);
    if (i >= 0) {
      urunler[i] = u;
    } else {
      urunler.add(u);
    }
    urunler.sort((a, b) => _adSirala(a.ad, b.ad));
    if (yeni && baslangic.values.any((n) => n > 0)) hareketSurum++;
    notifyListeners();
  }

  Future<void> urunSil(Urun u) async {
    await Api.toplu([Api.sil('urunler', u.id), Api.sil('resimler', u.id)]);
    urunler.removeWhere((x) => x.id == u.id);
    _resimler.remove(u.id);
    notifyListeners();
  }

  /// [delta] pozitif: giriş, negatif: çıkış.
  Future<void> stokDegistir(Urun u, String depoId, int delta,
      {String aciklama = ''}) async {
    final mevcut = u.depoda(depoId);
    if (delta < 0 && mevcut + delta < 0) {
      throw ApiHata('Depoda yeterli stok yok (mevcut: $mevcut).');
    }
    await Api.toplu([
      Api.artir('urunler', u.id, {'stok.$depoId': delta}),
      _hareketYaz(
        tur: delta > 0 ? 'giris' : 'cikis',
        u: u,
        kaynak: delta < 0 ? depoId : '',
        hedef: delta > 0 ? depoId : '',
        miktar: delta.abs(),
        aciklama: aciklama,
      ),
    ]);
    u.stok[depoId] = mevcut + delta;
    hareketSurum++;
    notifyListeners();
  }

  /// Ürünü sadece bir depodan kaldırır (diğer depolar etkilenmez).
  /// Depoda stok varsa, kalan miktar "çıkış" olarak kaydedilir.
  Future<void> depodanKaldir(Urun u, String depoId) async {
    final mevcut = u.depoda(depoId);
    final w = <Map<String, dynamic>>[
      // Alan değeri verilmeden maske yazılırsa o alan silinir
      Api.yaz('urunler', u.id, <String, dynamic>{}, maske: ['stok.$depoId']),
    ];
    if (mevcut > 0) {
      w.add(_hareketYaz(
        tur: 'cikis',
        u: u,
        kaynak: depoId,
        miktar: mevcut,
        aciklama: 'Ürün bu depodan kaldırıldı',
      ));
    }
    await Api.toplu(w);
    u.stok.remove(depoId);
    hareketSurum++;
    notifyListeners();
  }

  Future<void> transfer(Urun u, String kaynak, String hedef, int adet,
      {String aciklama = ''}) async {
    if (kaynak == hedef) {
      throw const ApiHata('Kaynak ve hedef depo aynı olamaz.');
    }
    final mevcut = u.depoda(kaynak);
    if (adet <= 0) throw const ApiHata('Miktar sıfırdan büyük olmalı.');
    if (adet > mevcut) {
      throw ApiHata('Kaynak depoda yeterli stok yok (mevcut: $mevcut).');
    }
    await Api.toplu([
      Api.artir('urunler', u.id, {'stok.$kaynak': -adet, 'stok.$hedef': adet}),
      _hareketYaz(
        tur: 'transfer',
        u: u,
        kaynak: kaynak,
        hedef: hedef,
        miktar: adet,
        aciklama: aciklama,
      ),
    ]);
    u.stok[kaynak] = mevcut - adet;
    u.stok[hedef] = u.depoda(hedef) + adet;
    hareketSurum++;
    notifyListeners();
  }

  /// Hareketler (yeniden eskiye). [urunId] verilirse sadece o ürünün hareketleri.
  /// [bas]/[bit]: tarih aralığı.
  Future<List<Hareket>> hareketler(
      {DateTime? bas, DateTime? bit, String? urunId, int limit = 300}) async {
    List<Map<String, dynamic>> l;
    if (urunId != null) {
      // Tek alan süzmesi (ek endeks gerekmez); tarih ve sıralama burada yapılır.
      l = await Api.sorgu('hareketler',
          limit: 1000, filtreler: [
            ['urun', 'EQUAL', urunId]
          ]);
    } else {
      final f = <List<dynamic>>[];
      if (bas != null) f.add(['zaman', 'GREATER_THAN_OR_EQUAL', bas]);
      if (bit != null) f.add(['zaman', 'LESS_THAN_OR_EQUAL', bit]);
      l = await Api.sorgu('hareketler',
          siralaAlan: 'zaman', limit: limit, filtreler: f);
    }
    var r = l.map(Hareket.fromMap).toList();
    if (urunId != null) {
      r = r.where((h) {
        final z = h.zaman;
        if (z == null) return true;
        if (bas != null && z.isBefore(bas)) return false;
        if (bit != null && z.isAfter(bit)) return false;
        return true;
      }).toList();
      r.sort((a, b) => (b.zaman ?? DateTime(2000)).compareTo(a.zaman ?? DateTime(2000)));
    }
    return r;
  }

  /// [sinir] tarihinden eski hareket kayıtlarının kimlikleri (silme kayıtları hariç).
  Future<List<String>> eskiHareketIdleri(DateTime sinir) async {
    final l = await Api.sorgu('hareketler',
        siralaAlan: 'zaman',
        azalan: false,
        limit: 5000,
        filtreler: [
          ['zaman', 'LESS_THAN', sinir]
        ]);
    return l
        .where((m) => (m['tur'] ?? '') != 'silme')
        .map((m) => m['id'] as String)
        .toList();
  }

  /// Eski hareket kayıtlarını siler ve kimin sildiğini bir "silme" kaydı olarak yazar.
  Future<void> eskiHareketleriSil(List<String> idler, DateTime sinir) async {
    final w = idler.map((id) => Api.sil('hareketler', id)).toList();
    final gun = '${sinir.day}.${sinir.month}.${sinir.year}';
    w.add(Api.yaz('hareketler', yeniId(), {
      'tur': 'silme',
      'urun': '',
      'urunad': 'Eski kayıtlar silindi',
      'kaynak': '',
      'kaynakad': '',
      'hedef': '',
      'hedefad': '',
      'miktar': idler.length,
      'aciklama': '$gun tarihinden eski ${idler.length} hareket kaydı silindi',
      'zaman': DateTime.now(),
      'kullanici': Api.email,
    }));
    for (var i = 0; i < w.length; i += 400) {
      await Api.toplu(w.sublist(i, min(i + 400, w.length)));
    }
    hareketSurum++;
    notifyListeners();
  }

  // ------------------------------------------------------------------- Resim

  Future<Uint8List?> resimGetir(String id) async {
    final c = _resimler[id];
    if (c != null) return c;
    final d = await Api.belge('resimler', id);
    if (d == null) return null;
    final b = base64Decode((d['veri'] ?? '') as String);
    _resimler[id] = b;
    return b;
  }

  // ------------------------------------------------------- Fabrika ayarları

  /// Tüm ürün, kategori, depo, resim ve hareket kayıtlarını siler.
  /// Yetkili kullanıcı listesi (izinli) silinmez.
  Future<void> fabrikaAyarlari() async {
    await yukle(); // sunucudaki güncel durumu al
    if (hata != null) throw ApiHata(hata!);
    final w = <Map<String, dynamic>>[];
    for (final u in urunler) {
      w.add(Api.sil('urunler', u.id));
      if (u.resim) w.add(Api.sil('resimler', u.id));
    }
    for (final k in kategoriler) {
      w.add(Api.sil('kategoriler', k.id));
    }
    for (final d in depolar) {
      w.add(Api.sil('depolar', d.id));
    }
    final h = await Api.liste('hareketler');
    for (final m in h) {
      w.add(Api.sil('hareketler', m['id'] as String));
    }
    for (var i = 0; i < w.length; i += 400) {
      await Api.toplu(w.sublist(i, min(i + 400, w.length)));
    }
    kategoriler = [];
    depolar = [];
    urunler = [];
    _resimler.clear();
    hareketSurum++;
    notifyListeners();
  }

  // ---------------------------------------------------------- Yetkili kullanıcı

  Future<List<Map<String, dynamic>>> izinliListele() async {
    final l = await Api.liste('izinli');
    return l
        .map((m) => {'id': m['id'], 'eposta': (m['eposta'] ?? m['id']) as String})
        .toList();
  }

  Future<void> izinliEkle(String eposta) async {
    final e = eposta.trim().toLowerCase();
    await Api.toplu([
      Api.yaz('izinli', e,
          {'eposta': e, 'ekleyen': Api.email, 'tarih': DateTime.now()})
    ]);
  }

  Future<void> izinliSil(String id) async {
    await Api.toplu([Api.sil('izinli', id)]);
  }

  // ---------------------------------------------------------- Personel

  /// {eposta, kabul}: kabul=false ise davet henüz kabul edilmemiş.
  Future<List<Map<String, dynamic>>> personelListele() async {
    final l = await Api.personelSorgu();
    final r = l
        .map((m) => {
              'eposta': (m['eposta'] ?? m['id']) as String,
              'kabul': m['kabul'] == true,
            })
        .toList();
    r.sort((a, b) => (a['eposta'] as String).compareTo(b['eposta'] as String));
    return r;
  }

  Future<void> personelEkle(String eposta) async {
    final e = eposta.trim().toLowerCase();
    await Api.toplu([
      Api.yaz('calisanlar', e, {
        'eposta': e,
        'yonetici': Api.uid,
        'yoneticiEposta': Api.email,
        'ana': Api.email == anaHesapEposta,
        'kabul': false,
        'tarih': DateTime.now(),
      })
    ]);
  }

  Future<void> personelSil(String eposta) async {
    await Api.toplu([Api.sil('calisanlar', eposta)]);
  }
}
