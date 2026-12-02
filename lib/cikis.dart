import 'package:flutter/material.dart';

import 'api.dart';
import 'ortak.dart';
import 'store.dart';
import 'transfer.dart';

/// Ürün çıkışı: bir depodan stok düşer, açıklama zorunludur.
class CikisEkrani extends StatefulWidget {
  const CikisEkrani({super.key});

  @override
  State<CikisEkrani> createState() => _CikisEkraniState();
}

class _CikisEkraniState extends State<CikisEkrani> {
  String? _urunId;
  String _depo = '';
  final _adet = TextEditingController();
  final _aciklama = TextEditingController();
  bool _mesgul = false;

  @override
  void dispose() {
    _adet.dispose();
    _aciklama.dispose();
    super.dispose();
  }

  void _urunSecildi(Urun u) {
    _urunId = u.id;
    _depo = '';
    for (final d in store.depolar) {
      if (u.depoda(d.id) > 0) {
        _depo = d.id;
        break;
      }
    }
  }

  Future<void> _yap(Urun u) async {
    final n = int.tryParse(_adet.text.trim()) ?? 0;
    final aciklama = _aciklama.text.trim();
    if (_depo.isEmpty) {
      bildir(context, 'Hangi depodan çıkacağını seçin.');
      return;
    }
    if (n <= 0) {
      bildir(context, 'Geçerli bir miktar girin.');
      return;
    }
    if (aciklama.isEmpty) {
      bildir(context, 'Açıklama yazın (örn. kime satıldı, neden çıktı).');
      return;
    }
    setState(() => _mesgul = true);
    try {
      await store.stokDegistir(u, _depo, -n, aciklama: aciklama);
      if (!mounted) return;
      bildir(context, 'Çıkış yapıldı: $n ${u.birim} ${store.depoAd(_depo)}');
      _adet.clear();
      _aciklama.clear();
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
        return Scaffold(
          appBar: AppBar(title: const Text('Ürün çıkışı')),
          body: store.depolar.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Önce "Depolar" sekmesinden bir depo ekleyin.',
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
                          if (s != null) setState(() => _urunSecildi(s));
                        },
                      ),
                    ),
                    if (u != null) ...[
                      const SizedBox(height: 16),
                      InputDecorator(
                        decoration: const InputDecoration(
                            labelText: 'Çıkacağı depo'),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            isDense: true,
                            value: _depo.isEmpty ? null : _depo,
                            hint: const Text('Seçin'),
                            items: store.depolar
                                .map((d) => DropdownMenuItem(
                                    value: d.id,
                                    child: Text(
                                        '${d.ad}  (${u.depoda(d.id)} ${u.birim})')))
                                .toList(),
                            onChanged: (v) => setState(() => _depo = v ?? ''),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _adet,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Çıkan miktar',
                          helperText: _depo.isEmpty
                              ? null
                              : 'Bu depoda ${u.depoda(_depo)} ${u.birim} var',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _aciklama,
                        maxLines: 3,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Açıklama *',
                          hintText: 'Örn: Ahmet Bey\'e satıldı, fire, iade...',
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _mesgul ? null : () => _yap(u),
                        icon: const Icon(Icons.logout),
                        label: const Text('Çıkışı kaydet'),
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}
