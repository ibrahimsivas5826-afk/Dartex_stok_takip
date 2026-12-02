import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';

class ApiHata implements Exception {
  final String mesaj;
  final int? kod;
  const ApiHata(this.mesaj, [this.kod]);
  @override
  String toString() => mesaj;
}

/// Firestore kimlikleri: harfle baslar, sadece harf-rakam icerir
/// (alan yolu olarak guvenle kullanilabilir).
String yeniId() {
  final r = Random.secure();
  const h = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return 'x${List.generate(14, (_) => h[r.nextInt(h.length)]).join()}';
}

Map<String, dynamic> _enc(dynamic v) {
  if (v == null) return {'nullValue': null};
  if (v is bool) return {'booleanValue': v};
  if (v is int) return {'integerValue': v.toString()};
  if (v is double) return {'doubleValue': v};
  if (v is DateTime) return {'timestampValue': v.toUtc().toIso8601String()};
  if (v is Map) {
    final f = <String, dynamic>{};
    v.forEach((k, x) => f[k.toString()] = _enc(x));
    return {
      'mapValue': {'fields': f}
    };
  }
  return {'stringValue': v.toString()};
}

dynamic _dec(Map<String, dynamic> v) {
  if (v.containsKey('stringValue')) return v['stringValue'];
  if (v.containsKey('integerValue')) return int.parse(v['integerValue'].toString());
  if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
  if (v.containsKey('booleanValue')) return v['booleanValue'];
  if (v.containsKey('timestampValue')) {
    return DateTime.parse(v['timestampValue'].toString()).toLocal();
  }
  if (v.containsKey('mapValue')) {
    final f = ((v['mapValue'] as Map)['fields'] ?? {}) as Map;
    final m = <String, dynamic>{};
    f.forEach((k, x) => m[k.toString()] = _dec(x as Map<String, dynamic>));
    return m;
  }
  return null;
}

Map<String, dynamic> _belgeyiCoz(Map<String, dynamic> d) {
  final ad = d['name'] as String;
  final m = <String, dynamic>{'id': ad.substring(ad.lastIndexOf('/') + 1)};
  final f = (d['fields'] ?? {}) as Map;
  f.forEach((k, v) => m[k.toString()] = _dec(v as Map<String, dynamic>));
  return m;
}

class Api {
  static String? _idToken;
  static String? _yenileme;
  static DateTime _bitis = DateTime.fromMillisecondsSinceEpoch(0);
  static String email = '';
  static String uid = '';
  static String _onEk = '';
  /// true: bu hesap bir yöneticinin personeli (yöneticinin stokunu kullanır).
  static bool personel = false;
  /// Henüz kabul edilmemiş personel daveti (varsa).
  static Map<String, dynamic>? davet;

  // E-posta dogrulamasi bekleyen oturum (tekrar mail gondermek icin)
  static String? _bekleyenToken;

  static bool get girisli => _idToken != null;

  static String get _kok =>
      'projects/$firebaseProjectId/databases/(default)/documents';
  static String get _taban => 'https://firestore.googleapis.com/v1/$_kok';

  /// Her kullanıcının verisi kendi alanında tutulur (birbirini göremez).
  /// Ana hesap eski verilerini kök alanda kullanmaya devam eder.
  static String get _on => _onEk;

  /// 'izinli' (yönetici listesi) ve 'calisanlar' (personel listesi) her zaman kökte kalır.
  static String _k(String koleksiyon) =>
      (koleksiyon == 'izinli' || koleksiyon == 'calisanlar')
          ? koleksiyon
          : '$_on$koleksiyon';

  /// Giriş yapan kişinin rolünü ve hangi stok alanını kullanacağını belirler.
  /// Ana hesap: eski (kök) alan. Yönetici: kendi alanı. Personel: yöneticisinin alanı.
  static Future<void> rolBelirle() async {
    personel = false;
    davet = null;
    if (email == anaHesapEposta) {
      _onEk = '';
      return;
    }
    _onEk = 'kullanicilar/$uid/'; // varsayılan: herkesin kendi ayrı alanı
    try {
      final j = await _istek('GET', '$_taban/calisanlar/$email')
          as Map<String, dynamic>;
      final d = _belgeyiCoz(j);
      if (d['kabul'] == true) {
        personel = true;
        _onEk = d['ana'] == true ? '' : 'kullanicilar/${d['yonetici']}/';
      } else {
        davet = d;
      }
    } on ApiHata catch (e) {
      if (e.kod != 403 && e.kod != 404) rethrow;
    }
  }

  /// Personel davetini kabul eder.
  static Future<void> davetKabul() async {
    await toplu([
      yaz('calisanlar', email, {'kabul': true})
    ]);
    await rolBelirle();
  }

  /// Daveti reddeder ya da personellikten ayrılır (kendi alanına dönülür).
  static Future<void> davetSil() async {
    await toplu([sil('calisanlar', email)]);
    await rolBelirle();
  }

  // ---------------------------------------------------------------- Kimlik

  static dynamic _coz(http.Response r) {
    if (r.bodyBytes.isEmpty) return <String, dynamic>{};
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  static String _authMesaj(Map<String, dynamic> j) {
    final err = j['error'];
    final m = (err is Map ? err['message'] : null)?.toString() ?? '';
    if (m.contains('EMAIL_EXISTS')) {
      return 'Bu e-posta ile zaten kayıt yapılmış. Giriş yapmayı deneyin.';
    }
    if (m.contains('INVALID_LOGIN_CREDENTIALS') ||
        m.contains('INVALID_PASSWORD') ||
        m.contains('EMAIL_NOT_FOUND')) {
      return 'E-posta veya şifre hatalı.';
    }
    if (m.contains('WEAK_PASSWORD')) return 'Şifre en az 6 karakter olmalı.';
    if (m.contains('INVALID_EMAIL')) return 'E-posta adresi geçersiz.';
    if (m.contains('TOO_MANY_ATTEMPTS')) {
      return 'Çok fazla deneme yapıldı. Biraz bekleyip tekrar deneyin.';
    }
    if (m.contains('OPERATION_NOT_ALLOWED')) {
      return 'E-posta/şifre girişi Firebase tarafında açık değil.';
    }
    if (m.contains('USER_DISABLED')) return 'Bu hesap devre dışı bırakılmış.';
    return 'Hata: $m';
  }

  static Future<Map<String, dynamic>> _authPost(
      String yol, Map<String, dynamic> govde) async {
    http.Response r;
    try {
      r = await http
          .post(
            Uri.parse(
                'https://identitytoolkit.googleapis.com/v1/accounts:$yol?key=$firebaseApiKey'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(govde),
          )
          .timeout(const Duration(seconds: 25));
    } catch (_) {
      throw const ApiHata(
          'İnternet bağlantısı kurulamadı. Bağlantınızı kontrol edin.');
    }
    final j = _coz(r) as Map<String, dynamic>;
    if (r.statusCode != 200) throw ApiHata(_authMesaj(j), r.statusCode);
    return j;
  }

  static Future<bool> _dogrulandiMi(String idToken) async {
    final j = await _authPost('lookup', {'idToken': idToken});
    final u = (j['users'] as List).first as Map;
    return u['emailVerified'] == true;
  }

  static Future<void> _oturumKur(Map<String, dynamic> j, String e) async {
    _idToken = j['idToken'] as String;
    _yenileme = j['refreshToken'] as String;
    _bitis = DateTime.now()
        .add(Duration(seconds: int.parse(j['expiresIn'].toString())));
    email = e;
    uid = (j['localId'] ?? '') as String;
    final p = await SharedPreferences.getInstance();
    await p.setString('rt', _yenileme!);
    await p.setString('em', e);
    await p.setString('uid', uid);
  }

  /// true: giriş tamam. false: e-posta henüz doğrulanmamış.
  static Future<bool> girisYap(String e, String sifre) async {
    final mail = e.trim().toLowerCase();
    final j = await _authPost('signInWithPassword',
        {'email': mail, 'password': sifre, 'returnSecureToken': true});
    final dogru = await _dogrulandiMi(j['idToken'] as String);
    if (!dogru) {
      _bekleyenToken = j['idToken'] as String;
      return false;
    }
    await _oturumKur(j, mail);
    await rolBelirle();
    return true;
  }

  /// Kayıt olur ve doğrulama e-postası gönderir.
  static Future<void> kayitOl(String e, String sifre) async {
    final mail = e.trim().toLowerCase();
    final j = await _authPost('signUp',
        {'email': mail, 'password': sifre, 'returnSecureToken': true});
    _bekleyenToken = j['idToken'] as String;
    await dogrulamaMailiGonder();
  }

  static Future<void> dogrulamaMailiGonder() async {
    final t = _bekleyenToken;
    if (t == null) throw const ApiHata('Önce giriş yapmayı deneyin.');
    await _authPost('sendOobCode', {'requestType': 'VERIFY_EMAIL', 'idToken': t});
  }

  static Future<bool> oturumYukle() async {
    final p = await SharedPreferences.getInstance();
    final rt = p.getString('rt');
    if (rt == null) return false;
    try {
      _yenileme = rt;
      email = p.getString('em') ?? '';
      await _yenile();
      await rolBelirle();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _yenile() async {
    http.Response r;
    try {
      r = await http
          .post(
            Uri.parse(
                'https://securetoken.googleapis.com/v1/token?key=$firebaseApiKey'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body:
                'grant_type=refresh_token&refresh_token=${Uri.encodeQueryComponent(_yenileme!)}',
          )
          .timeout(const Duration(seconds: 25));
    } catch (_) {
      throw const ApiHata('İnternet bağlantısı kurulamadı.');
    }
    final j = _coz(r) as Map<String, dynamic>;
    if (r.statusCode != 200) {
      throw ApiHata('Oturum süresi doldu, tekrar giriş yapın.', r.statusCode);
    }
    _idToken = j['id_token'] as String;
    _yenileme = j['refresh_token'] as String;
    _bitis = DateTime.now()
        .add(Duration(seconds: int.parse(j['expires_in'].toString())));
    if (j['user_id'] != null) uid = j['user_id'] as String;
    final p = await SharedPreferences.getInstance();
    await p.setString('rt', _yenileme!);
    await p.setString('uid', uid);
  }

  static Future<void> cikis() async {
    _idToken = null;
    _yenileme = null;
    _bekleyenToken = null;
    email = '';
    uid = '';
    _onEk = '';
    personel = false;
    davet = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('rt');
    await p.remove('em');
    await p.remove('uid');
  }

  // ------------------------------------------------------------- Firestore

  static Future<dynamic> _istek(String metod, String url,
      {Object? govde}) async {
    if (_idToken == null) throw const ApiHata('Giriş yapılmamış.', 401);
    if (DateTime.now().isAfter(_bitis.subtract(const Duration(minutes: 2)))) {
      await _yenile();
    }
    final h = {
      'Authorization': 'Bearer $_idToken',
      'Content-Type': 'application/json'
    };
    final u = Uri.parse(url);
    http.Response r;
    try {
      if (metod == 'GET') {
        r = await http.get(u, headers: h).timeout(const Duration(seconds: 40));
      } else {
        r = await http
            .post(u, headers: h, body: jsonEncode(govde ?? {}))
            .timeout(const Duration(seconds: 60));
      }
    } catch (_) {
      throw const ApiHata(
          'İnternet bağlantısı kurulamadı. Bağlantınızı kontrol edin.');
    }
    if (r.statusCode == 200) return _coz(r);
    if (r.statusCode == 404) throw const ApiHata('Kayıt bulunamadı.', 404);
    if (r.statusCode == 403) {
      throw const ApiHata(
          'Yetkiniz yok. E-postanızın doğrulanmış olması gerekir; doğruladıysanız çıkış yapıp tekrar giriş yapın.',
          403);
    }
    if (r.statusCode == 429) {
      throw const ApiHata(
          'Firebase ücretsiz günlük kullanım sınırı doldu. Yarın tekrar deneyin.',
          429);
    }
    throw ApiHata('Sunucu hatası (${r.statusCode}).', r.statusCode);
  }

  static Future<List<Map<String, dynamic>>> liste(String koleksiyon) async {
    final sonuc = <Map<String, dynamic>>[];
    String? sayfa;
    do {
      final url =
          '$_taban/${_k(koleksiyon)}?pageSize=300${sayfa != null ? '&pageToken=${Uri.encodeQueryComponent(sayfa)}' : ''}';
      final j = await _istek('GET', url) as Map<String, dynamic>;
      for (final d in (j['documents'] ?? []) as List) {
        sonuc.add(_belgeyiCoz(d as Map<String, dynamic>));
      }
      sayfa = j['nextPageToken'] as String?;
    } while (sayfa != null);
    return sonuc;
  }

  static Future<Map<String, dynamic>?> belge(String koleksiyon, String id) async {
    try {
      final j = await _istek('GET', '$_taban/${_k(koleksiyon)}/$id')
          as Map<String, dynamic>;
      return _belgeyiCoz(j);
    } on ApiHata catch (e) {
      if (e.kod == 404) return null;
      rethrow;
    }
  }

  /// [filtreler]: her biri [alan, işlem, değer]. İşlem: EQUAL,
  /// GREATER_THAN_OR_EQUAL, LESS_THAN, LESS_THAN_OR_EQUAL ...
  static Future<List<Map<String, dynamic>>> sorgu(String koleksiyon,
      {String? siralaAlan,
      bool azalan = true,
      int limit = 100,
      List<List<dynamic>> filtreler = const []}) async {
    final ust = _on.isEmpty ? '' : '/${_on.substring(0, _on.length - 1)}';
    final q = <String, dynamic>{
      'from': [
        {'collectionId': koleksiyon}
      ],
      'limit': limit,
    };
    if (filtreler.isNotEmpty) {
      final fl = filtreler
          .map((f) => {
                'fieldFilter': {
                  'field': {'fieldPath': f[0] as String},
                  'op': f[1] as String,
                  'value': _enc(f[2]),
                }
              })
          .toList();
      q['where'] = fl.length == 1
          ? fl.first
          : {
              'compositeFilter': {'op': 'AND', 'filters': fl}
            };
    }
    if (siralaAlan != null) {
      q['orderBy'] = [
        {
          'field': {'fieldPath': siralaAlan},
          'direction': azalan ? 'DESCENDING' : 'ASCENDING'
        }
      ];
    }
    final j = await _istek('POST', '$_taban$ust:runQuery',
        govde: {'structuredQuery': q}) as List;
    final sonuc = <Map<String, dynamic>>[];
    for (final e in j) {
      final d = (e as Map)['document'];
      if (d != null) sonuc.add(_belgeyiCoz(d as Map<String, dynamic>));
    }
    return sonuc;
  }

  /// Giriş yapan yöneticinin personel kayıtları.
  static Future<List<Map<String, dynamic>>> personelSorgu() async {
    final j = await _istek('POST', '$_taban:runQuery', govde: {
      'structuredQuery': {
        'from': [
          {'collectionId': 'calisanlar'}
        ],
        'where': {
          'fieldFilter': {
            'field': {'fieldPath': 'yonetici'},
            'op': 'EQUAL',
            'value': {'stringValue': uid}
          }
        },
        'limit': 200,
      }
    }) as List;
    final sonuc = <Map<String, dynamic>>[];
    for (final e in j) {
      final d = (e as Map)['document'];
      if (d != null) sonuc.add(_belgeyiCoz(d as Map<String, dynamic>));
    }
    return sonuc;
  }

  /// Belge yazar/günceller. Sadece [maske] alanları değişir (varsayılan: verilen alanlar).
  static Map<String, dynamic> yaz(
      String koleksiyon, String id, Map<String, dynamic> alanlar,
      {List<String>? maske}) {
    final f = <String, dynamic>{};
    alanlar.forEach((k, v) => f[k] = _enc(v));
    return {
      'update': {'name': '$_kok/${_k(koleksiyon)}/$id', 'fields': f},
      'updateMask': {'fieldPaths': maske ?? alanlar.keys.toList()},
    };
  }

  /// Var olan belgede sayı alanlarını atomik olarak artırır/azaltır.
  static Map<String, dynamic> artir(
      String koleksiyon, String id, Map<String, int> degisim) {
    return {
      'transform': {
        'document': '$_kok/${_k(koleksiyon)}/$id',
        'fieldTransforms': degisim.entries
            .map((e) => {
                  'fieldPath': e.key,
                  'increment': {'integerValue': e.value.toString()}
                })
            .toList(),
      },
      'currentDocument': {'exists': true},
    };
  }

  static Map<String, dynamic> sil(String koleksiyon, String id) {
    return {'delete': '$_kok/${_k(koleksiyon)}/$id'};
  }

  /// Tüm yazmalar tek seferde (hepsi olur ya da hiçbiri).
  static Future<void> toplu(List<Map<String, dynamic>> yazmalar) async {
    await _istek('POST', '$_taban:commit', govde: {'writes': yazmalar});
  }
}
