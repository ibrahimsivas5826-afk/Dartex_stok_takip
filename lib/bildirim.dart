import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'api.dart';
import 'store.dart';

final FlutterLocalNotificationsPlugin _eklenti =
    FlutterLocalNotificationsPlugin();
bool _hazir = false;

Future<void> _eklentiBaslat() async {
  if (_hazir) return;
  const ayar = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'));
  await _eklenti.initialize(ayar);
  _hazir = true;
}

/// Arka planda (uygulama kapalıyken) yaklaşık 15 dakikada bir çalışır.
@pragma('vm:entry-point')
void bildirimGorevi() {
  Workmanager().executeTask((gorev, girdi) async {
    try {
      await bildirimKontrol(false);
    } catch (_) {}
    return true;
  });
}

/// Giriş yapıldıktan sonra bir kez çağrılır: izin ister, arka plan kontrolünü kurar.
Future<void> bildirimleriKur() async {
  try {
    await _eklentiBaslat();
    final a = _eklenti.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    await Workmanager().initialize(bildirimGorevi);
    await Workmanager().registerPeriodicTask(
      'stok-kontrol',
      'stokKontrol',
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
    );
  } catch (_) {}
}

Future<bool> bildirimAcikMi() async {
  final p = await SharedPreferences.getInstance();
  await p.reload();
  return p.getBool('bildirim_acik') ?? true;
}

/// Başkalarının yaptığı yeni hareketleri kontrol eder, varsa bildirim gösterir.
/// [girisHazir]: uygulama açıkken true (oturum zaten yüklü).
Future<void> bildirimKontrol(bool girisHazir) async {
  try {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    if (!(p.getBool('bildirim_acik') ?? true)) return;
    if (!girisHazir) {
      final ok = await Api.oturumYukle();
      if (!ok) return;
    }
    if (!Api.girisli) return;
    final anahtar = 'bs_${Api.uid}';
    final son = p.getInt(anahtar);
    if (son == null) {
      await p.setInt(anahtar, DateTime.now().millisecondsSinceEpoch);
      return;
    }
    final bas = DateTime.fromMillisecondsSinceEpoch(son + 1);
    final l = await store.hareketler(bas: bas, limit: 50);
    if (l.isEmpty) return;
    var enYeni = son;
    final digerleri = <Hareket>[];
    for (final h in l) {
      final z = h.zaman?.millisecondsSinceEpoch ?? 0;
      if (z > enYeni) enYeni = z;
      if (h.kullanici != Api.email && h.tur != 'silme') digerleri.add(h);
    }
    await p.setInt(anahtar, enYeni);
    if (digerleri.isEmpty) return;
    await _eklentiBaslat();
    const detay = NotificationDetails(
      android: AndroidNotificationDetails(
        'stok_hareket',
        'Stok hareketleri',
        channelDescription: 'Diğer kullanıcıların yaptığı stok giriş, çıkış ve transferleri',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    String kim(Hareket h) =>
        h.kullanici.contains('@') ? h.kullanici.split('@').first : h.kullanici;
    String ozet(Hareket h) {
      switch (h.tur) {
        case 'giris':
          return '${kim(h)}: ${h.urunAd} giriş +${h.miktar} (${h.hedefAd})';
        case 'cikis':
          return '${kim(h)}: ${h.urunAd} çıkış -${h.miktar} (${h.kaynakAd})';
        default:
          return '${kim(h)}: ${h.urunAd} transfer ${h.miktar} (${h.kaynakAd} → ${h.hedefAd})';
      }
    }

    if (digerleri.length <= 3) {
      var id = DateTime.now().millisecondsSinceEpoch % 100000;
      for (final h in digerleri) {
        await _eklenti.show(id++, 'Stok hareketi', ozet(h), detay);
      }
    } else {
      await _eklenti.show(
          DateTime.now().millisecondsSinceEpoch % 100000,
          'Stok hareketi',
          '${digerleri.length} yeni hareket var. Son: ${ozet(digerleri.first)}',
          detay);
    }
  } catch (_) {}
}

/// Ayarlar ekranındaki bildirim açma/kapama anahtarı.
class BildirimAyari extends StatefulWidget {
  const BildirimAyari({super.key});

  @override
  State<BildirimAyari> createState() => _BildirimAyariState();
}

class _BildirimAyariState extends State<BildirimAyari> {
  bool _acik = true;

  @override
  void initState() {
    super.initState();
    bildirimAcikMi().then((v) {
      if (mounted) setState(() => _acik = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      secondary: const Icon(Icons.notifications_outlined),
      title: const Text('Hareket bildirimleri'),
      subtitle: const Text(
          'Başka biri ürün girişi/çıkışı/transfer yapınca bildirim gelir'),
      value: _acik,
      onChanged: (v) async {
        setState(() => _acik = v);
        final p = await SharedPreferences.getInstance();
        await p.setBool('bildirim_acik', v);
      },
    );
  }
}
