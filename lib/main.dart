import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'bildirim.dart';
import 'ayarlar.dart';
import 'cikis.dart';
import 'depolar.dart';
import 'giris.dart';
import 'hareketler.dart';
import 'ortak.dart';
import 'store.dart';
import 'transfer.dart';
import 'urunler.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DartexStokApp());
}

class DartexStokApp extends StatelessWidget {
  const DartexStokApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dartex Stok Takip',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B5ED7)),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: const Acilis(),
    );
  }
}

class Acilis extends StatefulWidget {
  const Acilis({super.key});

  @override
  State<Acilis> createState() => _AcilisState();
}

class _AcilisState extends State<Acilis> {
  bool? _girisli; // null: kontrol ediliyor

  @override
  void initState() {
    super.initState();
    Api.oturumYukle().then((ok) {
      if (!mounted) return;
      if (ok) store.yukle();
      setState(() => _girisli = ok);
    });
  }

  void _girisTamam() {
    store.yukle();
    setState(() => _girisli = true);
  }

  Future<void> _cikis() async {
    await Api.cikis();
    store.temizle();
    if (mounted) setState(() => _girisli = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_girisli == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_girisli == false) return GirisEkrani(onTamam: _girisTamam);
    return AnaEkran(onCikis: _cikis);
  }
}

class AnaEkran extends StatefulWidget {
  final Future<void> Function() onCikis;
  const AnaEkran({super.key, required this.onCikis});

  @override
  State<AnaEkran> createState() => _AnaEkranState();
}

class _AnaEkranState extends State<AnaEkran> {
  int _sekme = 0;
  Timer? _bildirimZamani;

  @override
  void dispose() {
    _bildirimZamani?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    bildirimleriKur();
    // Uygulama açıkken dakikada bir başkalarının hareketlerine bakar.
    _bildirimZamani = Timer.periodic(
        const Duration(seconds: 60), (_) => bildirimKontrol(true));
    if (Api.davet != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _davetSor());
    }
  }

  Future<void> _davetSor() async {
    final d = Api.davet;
    if (d == null || !mounted) return;
    final kim = (d['yoneticiEposta'] ?? 'Bir yönetici').toString();
    final ok = await onayla(
        context,
        'Personel daveti',
        '$kim sizi personeli olarak ekledi. Katılırsanız onun stokunu kullanırsınız (kendi stokunuza Ayarlar > "Personellikten ayrıl" ile dönebilirsiniz). Katılmak ister misiniz?',
        evet: 'Katıl');
    if (!mounted) return;
    try {
      if (ok) {
        await Api.davetKabul();
        store.temizle();
        store.hareketSurum++;
        store.yukle();
        setState(() {});
      } else {
        await Api.davetSil();
      }
    } on ApiHata catch (e) {
      if (mounted) bildir(context, e.mesaj);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sayfalar = <Widget>[
      const UrunlerEkrani(),
      const DepolarEkrani(),
      const TransferEkrani(),
      const CikisEkrani(),
      HareketlerEkrani(aktif: _sekme == 4),
      AyarlarEkrani(onCikis: widget.onCikis),
    ];
    return Scaffold(
      body: IndexedStack(index: _sekme, children: sayfalar),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _sekme,
        onDestinationSelected: (i) => setState(() => _sekme = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: 'Ürünler'),
          NavigationDestination(
              icon: Icon(Icons.warehouse_outlined),
              selectedIcon: Icon(Icons.warehouse),
              label: 'Depolar'),
          NavigationDestination(
              icon: Icon(Icons.swap_horiz), label: 'Transfer'),
          NavigationDestination(icon: Icon(Icons.logout), label: 'Çıkış'),
          NavigationDestination(
              icon: Icon(Icons.history), label: 'Hareket'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Ayarlar'),
        ],
      ),
    );
  }
}
