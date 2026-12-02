import 'package:flutter/material.dart';

import 'ortak.dart';
import 'store.dart';

class HareketlerEkrani extends StatefulWidget {
  const HareketlerEkrani({super.key});

  @override
  State<HareketlerEkrani> createState() => _HareketlerEkraniState();
}

class _HareketlerEkraniState extends State<HareketlerEkrani> {
  Future<List<Hareket>>? _f;

  void _yukle() {
    setState(() => _f = store.hareketler());
  }

  @override
  Widget build(BuildContext context) {
    // Sekme ilk kez gösterildiğinde yükle (ücretsiz okuma kotasını gereksiz harcama)
    _f ??= store.hareketler();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hareketler'),
        actions: [
          IconButton(
              tooltip: 'Yenile',
              onPressed: _yukle,
              icon: const Icon(Icons.refresh)),
        ],
      ),
      body: FutureBuilder<List<Hareket>>(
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
          final l = s.data ?? [];
          if (l.isEmpty) {
            return const Center(child: Text('Henüz hareket yok.'));
          }
          return RefreshIndicator(
            onRefresh: () async {
              final yeni = store.hareketler();
              setState(() => _f = yeni);
              await yeni;
            },
            child: ListView.separated(
              itemCount: l.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final h = l[i];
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
                  default:
                    ikon = Icons.swap_horiz;
                    renk = Colors.blue.shade700;
                    ozet = '${h.kaynakAd} → ${h.hedefAd}: ${h.miktar}';
                }
                final alt = [
                  ozet,
                  if (h.aciklama.isNotEmpty) h.aciklama,
                  '${tarihYaz(h.zaman)}  ${h.kullanici}',
                ].join('\n');
                return ListTile(
                  leading: Icon(ikon, color: renk),
                  title: Text(h.urunAd),
                  subtitle: Text(alt),
                  isThreeLine: true,
                );
              },
            ),
          );
        },
      ),
    );
  }
}
