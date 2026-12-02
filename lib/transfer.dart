import 'package:flutter/material.dart';

import 'api.dart';
import 'ortak.dart';
import 'store.dart';

Future<Urun?> urunSec(BuildContext context) {
  return showModalBottomSheet<Urun>(
    context: context,
    isScrollControlled: true,
    builder: (c) {
      String ara = '';
      return StatefulBuilder(builder: (c, setS) {
        final a = ara.toLowerCase();
        final l = store.urunler
            .where((u) =>
                a.isEmpty ||
                u.ad.toLowerCase().contains(a) ||
                u.kod.toLowerCase().contains(a))
            .toList();
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
          child: SizedBox(
            height: MediaQuery.of(c).size.height * 0.75,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Ürün ara',
                        isDense: true),
                    onChanged: (v) => setS(() => ara = v),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: l.length,
                    itemBuilder: (c, i) => ListTile(
                      leading: urunKucuk(l[i], boyut: 40),
                      title: Text(l[i].ad),
                      subtitle: Text('Toplam: ${l[i].toplam} ${l[i].birim}'),
                      onTap: () => Navigator.pop(c, l[i]),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      });
    },
  );
}

class TransferEkrani extends StatefulWidget {
  final String? urunId;
  final bool sekme; // true: alt menüdeki sekme, false: ürün sayfasından açıldı
  const TransferEkrani({super.key, this.urunId, this.sekme = true});

  @override
  State<TransferEkrani> createState() => _TransferEkraniState();
}

class _TransferEkraniState extends State<TransferEkrani> {
  String? _urunId;
  String _kaynak = '';
  String _hedef = '';
  final _adet = TextEditingController();
  final _aciklama = TextEditingController();
  bool _mesgul = false;

  @override
  void initState() {
    super.initState();
    if (widget.urunId != null) _urunSec(store.urunBul(widget.urunId!));
  }

  @override
  void dispose() {
    _adet.dispose();
    _aciklama.dispose();
    super.dispose();
  }

  void _urunSec(Urun? u) {
    _urunId = u?.id;
    _kaynak = '';
    _hedef = '';
    if (u != null) {
      for (final d in store.depolar) {
        if (u.depoda(d.id) > 0) {
          _kaynak = d.id;
          break;
        }
      }
    }
  }

  Future<void> _yap(Urun u) async {
    final n = int.tryParse(_adet.text.trim()) ?? 0;
    if (_kaynak.isEmpty || _hedef.isEmpty) {
      bildir(context, 'Kaynak ve hedef depoyu seçin.');
      return;
    }
    if (n <= 0) {
      bildir(context, 'Geçerli bir miktar girin.');
      return;
    }
    setState(() => _mesgul = true);
    try {
      await store.transfer(u, _kaynak, _hedef, n, aciklama: _aciklama.text.trim());
      if (!mounted) return;
      bildir(context,
          'Transfer yapıldı: $n ${u.birim} ${store.depoAd(_kaynak)} → ${store.depoAd(_hedef)}');
      _adet.clear();
      _aciklama.clear();
      if (!widget.sekme) {
        Navigator.pop(context);
        return;
      }
    } on ApiHata catch (e) {
      if (mounted) bildir(context, e.mesaj);
    }
    if (mounted) setState(() => _mesgul = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final u = _urunId == null ? null : store.urunBul(_urunId!);
        final depolar = store.depolar;
        return Scaffold(
          appBar: AppBar(title: const Text('Depolar arası transfer')),
          body: depolar.length < 2
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                        'Transfer yapabilmek için en az 2 depo olmalı.\n"Depolar" sekmesinden yeni depo ekleyin.',
                        textAlign: TextAlign.center),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: ListTile(
                        leading: u == null
                            ? const Icon(Icons.inventory_2_outlined)
                            : urunKucuk(u),
                        title: Text(u?.ad ?? 'Ürün seçin'),
                        subtitle: u == null
                            ? null
                            : Text('Toplam: ${u.toplam} ${u.birim}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final s = await urunSec(context);
                          if (s != null) setState(() => _urunSec(s));
                        },
                      ),
                    ),
                    if (u != null) ...[
                      const SizedBox(height: 16),
                      InputDecorator(
                        decoration:
                            const InputDecoration(labelText: 'Kaynak depo (nereden)'),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            isDense: true,
                            value: _kaynak.isEmpty ? null : _kaynak,
                            hint: const Text('Seçin'),
                            items: depolar
                                .map((d) => DropdownMenuItem(
                                    value: d.id,
                                    child: Text(
                                        '${d.ad}  (${u.depoda(d.id)} ${u.birim})')))
                                .toList(),
                            onChanged: (v) => setState(() {
                              _kaynak = v ?? '';
                              if (_hedef == _kaynak) _hedef = '';
                            }),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      InputDecorator(
                        decoration:
                            const InputDecoration(labelText: 'Hedef depo (nereye)'),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            isDense: true,
                            value: _hedef.isEmpty ? null : _hedef,
                            hint: const Text('Seçin'),
                            items: depolar
                                .where((d) => d.id != _kaynak)
                                .map((d) => DropdownMenuItem(
                                    value: d.id,
                                    child: Text(
                                        '${d.ad}  (${u.depoda(d.id)} ${u.birim})')))
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _hedef = v ?? ''),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _adet,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Miktar',
                          helperText: _kaynak.isEmpty
                              ? null
                              : 'Kaynak depoda ${u.depoda(_kaynak)} ${u.birim} var',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _aciklama,
                        decoration: const InputDecoration(
                            labelText: 'Açıklama (isteğe bağlı)'),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _mesgul ? null : () => _yap(u),
                        icon: const Icon(Icons.swap_horiz),
                        label: const Text('Transfer yap'),
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}
