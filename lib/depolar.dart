import 'package:flutter/material.dart';

import 'api.dart';
import 'ortak.dart';
import 'store.dart';
import 'urunler.dart';

class DepolarEkrani extends StatelessWidget {
  const DepolarEkrani({super.key});

  Future<void> _ekle(BuildContext c) async {
    final ad = await metinSor(c, 'Yeni depo', etiket: 'Depo adı');
    if (ad == null) return;
    try {
      await store.depoEkle(ad);
    } on ApiHata catch (e) {
      if (c.mounted) bildir(c, e.mesaj);
    }
  }

  Future<void> _adDegistir(BuildContext c, Depo d) async {
    final ad = await metinSor(c, 'Depo adını değiştir',
        ilk: d.ad, etiket: 'Depo adı');
    if (ad == null) return;
    try {
      await store.depoAdDegistir(d, ad);
    } on ApiHata catch (e) {
      if (c.mounted) bildir(c, e.mesaj);
    }
  }

  Future<void> _sil(BuildContext c, Depo d) async {
    final ok = await onayla(c, 'Depoyu sil', '"${d.ad}" deposu silinecek.');
    if (!ok) return;
    try {
      await store.depoSil(d);
    } on ApiHata catch (e) {
      if (c.mounted) bildir(c, e.mesaj);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Depolar')),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _ekle(context),
            icon: const Icon(Icons.add),
            label: const Text('Yeni depo'),
          ),
          body: RefreshIndicator(
            onRefresh: store.yukle,
            child: store.depolar.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 120),
                      Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                              'Henüz depo yok.\nSağ alttaki "Yeni depo" düğmesiyle ilk deponuzu oluşturun.',
                              textAlign: TextAlign.center),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 90, top: 8),
                    itemCount: store.depolar.length,
                    itemBuilder: (context, i) {
                      final d = store.depolar[i];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        child: ListTile(
                          leading: const Icon(Icons.warehouse_outlined),
                          title: Text(d.ad),
                          subtitle: Text(
                              '${store.depoCesit(d.id)} çeşit ürün • ${store.depoToplam(d.id)} adet'),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) {
                              if (v == 'ad') _adDegistir(context, d);
                              if (v == 'sil') _sil(context, d);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'ad', child: Text('Adını değiştir')),
                              PopupMenuItem(value: 'sil', child: Text('Sil')),
                            ],
                          ),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => DepoDetay(depoId: d.id))),
                        ),
                      );
                    },
                  ),
          ),
        );
      },
    );
  }
}

class DepoDetay extends StatelessWidget {
  final String depoId;
  const DepoDetay({super.key, required this.depoId});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final d = store.depoBul(depoId);
        if (d == null) {
          return Scaffold(
              appBar: AppBar(),
              body: const Center(child: Text('Bu depo artık yok.')));
        }
        final liste = store.urunler.where((u) => u.depoda(depoId) > 0).toList();
        return Scaffold(
          appBar: AppBar(title: Text(d.ad)),
          body: liste.isEmpty
              ? const Center(child: Text('Bu depoda ürün yok.'))
              : ListView.separated(
                  itemCount: liste.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final u = liste[i];
                    return ListTile(
                      leading: urunKucuk(u),
                      title: Text(u.ad),
                      subtitle: u.kategori.isEmpty
                          ? null
                          : Text(store.kategoriAd(u.kategori)),
                      trailing: Text('${u.depoda(depoId)} ${u.birim}',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => UrunDetay(urunId: u.id))),
                    );
                  },
                ),
        );
      },
    );
  }
}
