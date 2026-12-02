import 'package:flutter/material.dart';

import 'api.dart';
import 'ortak.dart';
import 'store.dart';

String _gm(DateTime? d) {
  if (d == null) return '';
  String iki(int n) => n.toString().padLeft(2, '0');
  return '${iki(d.day)}.${iki(d.month)}.${d.year}';
}

class HareketlerEkrani extends StatefulWidget {
  /// Sekme şu an görünüyorsa true (liste sadece o zaman yüklenir/yenilenir).
  final bool aktif;

  /// Verilirse sadece bu ürünün hareketleri gösterilir.
  final String? urunId;
  final String? baslik;
  const HareketlerEkrani(
      {super.key, this.aktif = false, this.urunId, this.baslik});

  @override
  State<HareketlerEkrani> createState() => _HareketlerEkraniState();
}

class _HareketlerEkraniState extends State<HareketlerEkrani> {
  Future<List<Hareket>>? _f;
  int _surum = -1;
  String _secim = 'tumu';
  DateTime? _bas;
  DateTime? _bit;
  String? _kisi;

  bool get _urunSayfasi => widget.urunId != null;

  @override
  void initState() {
    super.initState();
    if (_urunSayfasi) _f = _getir();
  }

  Future<List<Hareket>> _getir() =>
      store.hareketler(bas: _bas, bit: _bit, urunId: widget.urunId);

  void _yukle() {
    setState(() {
      _surum = store.hareketSurum;
      _f = _getir();
    });
  }

  void _secimYap(String s) {
    final n = DateTime.now();
    final bugun = DateTime(n.year, n.month, n.day);
    DateTime? bas;
    switch (s) {
      case 'bugun':
        bas = bugun;
        break;
      case 'hafta':
        bas = bugun.subtract(Duration(days: n.weekday - 1));
        break;
      case 'ay':
        bas = DateTime(n.year, n.month, 1);
        break;
      case 'yil':
        bas = DateTime(n.year, 1, 1);
        break;
      default:
        bas = null;
    }
    _secim = s;
    _bas = bas;
    _bit = null;
    _kisi = null;
    _yukle();
  }

  Future<void> _aralikSec() async {
    final n = DateTime.now();
    final son = DateTime(n.year, n.month, n.day).add(const Duration(days: 1));
    DateTimeRange? ilk;
    if (_secim == 'ozel' && _bas != null && _bit != null) {
      ilk = DateTimeRange(
          start: DateTime(_bas!.year, _bas!.month, _bas!.day),
          end: DateTime(_bit!.year, _bit!.month, _bit!.day));
    }
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: son,
      initialDateRange: ilk,
      helpText: 'Tarih aralığı seçin',
    );
    if (r == null) return;
    _secim = 'ozel';
    _bas = DateTime(r.start.year, r.start.month, r.start.day);
    _bit = DateTime(r.end.year, r.end.month, r.end.day, 23, 59, 59);
    _kisi = null;
    _yukle();
  }

  Future<void> _eskiSil() async {
    final sinir = DateTime.now().subtract(const Duration(days: 365));
    bildir(context, 'Eski kayıtlar aranıyor...');
    try {
      final idler = await store.eskiHareketIdleri(sinir);
      if (!mounted) return;
      if (idler.isEmpty) {
        bildir(context, '1 yıldan eski hareket kaydı yok.');
        return;
      }
      final ok = await onayla(
          context,
          'Eski kayıtları sil',
          '${_gm(sinir)} tarihinden eski ${idler.length} hareket kaydı kalıcı olarak silinecek. Stok sayıları değişmez. Silme işlemi, sizin e-postanızla birlikte hareket listesine kaydedilir. Geri alınamaz.',
          evet: 'Sil');
      if (!ok || !mounted) return;
      bildir(context, 'Siliniyor, lütfen bekleyin...');
      await store.eskiHareketleriSil(idler, sinir);
      if (!mounted) return;
      bildir(context, '${idler.length} kayıt silindi.');
      _yukle();
    } on ApiHata catch (e) {
      if (mounted) bildir(context, e.mesaj);
    }
  }

  Widget _chip(String k, String ad, VoidCallback tikla) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(ad),
        selected: _secim == k,
        onSelected: (_) => tikla(),
      ),
    );
  }

  Widget _secimler() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          _chip('tumu', 'Tümü', () => _secimYap('tumu')),
          _chip('bugun', 'Bugün', () => _secimYap('bugun')),
          _chip('hafta', 'Bu hafta', () => _secimYap('hafta')),
          _chip('ay', 'Bu ay', () => _secimYap('ay')),
          _chip('yil', 'Bu yıl', () => _secimYap('yil')),
          _chip(
              'ozel',
              _secim == 'ozel'
                  ? '${_gm(_bas)} - ${_gm(_bit)}'
                  : 'Tarih aralığı',
              _aralikSec),
        ],
      ),
    );
  }

  Widget _satir(Hareket h) {
    IconData ikon;
    Color renk;
    String ozet;
    switch (h.tur) {
      case 'giris':
        ikon = Icons.add_circle_outline;
        renk = Colors.green.shade700;
        ozet = '${h.hedefAd}: +${h.miktar}';
        break;
      case 'cikis':
        ikon = Icons.remove_circle_outline;
        renk = Colors.red.shade700;
        ozet = '${h.kaynakAd}: -${h.miktar}';
        break;
      case 'silme':
        ikon = Icons.delete_sweep_outlined;
        renk = Colors.grey.shade700;
        ozet = '';
        break;
      default:
        ikon = Icons.swap_horiz;
        renk = Colors.blue.shade700;
        ozet = '${h.kaynakAd} → ${h.hedefAd}: ${h.miktar}';
    }
    final yapan = h.tur == 'silme' ? 'Silen' : 'Yapan';
    final alt = [
      if (ozet.isNotEmpty) ozet,
      if (h.aciklama.isNotEmpty) h.aciklama,
      tarihYaz(h.zaman),
      if (h.kullanici.isNotEmpty) '$yapan: ${h.kullanici}',
    ].join('\n');
    return ListTile(
      leading: Icon(ikon, color: renk),
      title: Text(h.urunAd),
      subtitle: Text(alt),
      isThreeLine: true,
    );
  }

  Widget _icerik() {
    return FutureBuilder<List<Hareket>>(
      future: _f,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${s.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: _yukle, child: const Text('Tekrar dene')),
                ],
              ),
            ),
          );
        }
        final tum = s.data ?? [];
        final kisiler = tum
            .map((h) => h.kullanici)
            .where((k) => k.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
        final secili = kisiler.contains(_kisi) ? _kisi : null;
        final l =
            secili == null ? tum : tum.where((h) => h.kullanici == secili).toList();
        return Column(
          children: [
            if (kisiler.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<String?>(
                  value: secili,
                  isExpanded: true,
                  hint: const Text('Tüm kişiler'),
                  items: [
                    const DropdownMenuItem<String?>(
                        value: null, child: Text('Tüm kişiler')),
                    ...kisiler.map((k) =>
                        DropdownMenuItem<String?>(value: k, child: Text(k))),
                  ],
                  onChanged: (v) => setState(() => _kisi = v),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  !_urunSayfasi && tum.length >= 300
                      ? '${l.length} hareket (en yeni 300 gösteriliyor; tarih aralığını daraltın)'
                      : '${l.length} hareket',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
            Expanded(
              child: l.isEmpty
                  ? const Center(child: Text('Bu aralıkta hareket yok.'))
                  : RefreshIndicator(
                      onRefresh: () async {
                        final yeni = _getir();
                        setState(() => _f = yeni);
                        await yeni;
                      },
                      child: ListView.separated(
                        itemCount: l.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) => _satir(l[i]),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        // Sekme açıkken ve liste eskimişse yeniden yükle
        if (!_urunSayfasi &&
            widget.aktif &&
            (_f == null || _surum != store.hareketSurum)) {
          _surum = store.hareketSurum;
          _f = _getir();
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.baslik ?? 'Hareketler',
                overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                  tooltip: 'Yenile',
                  onPressed: _yukle,
                  icon: const Icon(Icons.refresh)),
              if (!_urunSayfasi)
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'eski') _eskiSil();
                  },
                  itemBuilder: (c) => const [
                    PopupMenuItem<String>(
                        value: 'eski',
                        child: Text('1 yıldan eski kayıtları sil')),
                  ],
                ),
            ],
          ),
          body: Column(
            children: [
              _secimler(),
              Expanded(
                child: _f == null ? const SizedBox.shrink() : _icerik(),
              ),
            ],
          ),
        );
      },
    );
  }
}
