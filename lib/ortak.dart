import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import 'store.dart';

void bildir(BuildContext c, String m) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));
}

String _iki(int n) => n.toString().padLeft(2, '0');

String tarihYaz(DateTime? d) {
  if (d == null) return '';
  return '${_iki(d.day)}.${_iki(d.month)}.${d.year} ${_iki(d.hour)}:${_iki(d.minute)}';
}

/// Küçük önizleme üretir (liste görünümü için). Başarısızsa null.
Uint8List? kucukResim(Uint8List b) {
  try {
    final im = img.decodeImage(b);
    if (im == null) return null;
    final k = im.width >= im.height
        ? img.copyResize(im, width: 120)
        : img.copyResize(im, height: 120);
    return Uint8List.fromList(img.encodeJpg(k, quality: 60));
  } catch (_) {
    return null;
  }
}

class MiktarSonuc {
  final int miktar;
  final String aciklama;
  const MiktarSonuc(this.miktar, this.aciklama);
}

Future<MiktarSonuc?> miktarSor(BuildContext context, String baslik,
    {String onay = 'Kaydet'}) {
  final m = TextEditingController();
  final a = TextEditingController();
  return showDialog<MiktarSonuc>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(baslik),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: m,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Miktar'),
          ),
          TextField(
            controller: a,
            decoration:
                const InputDecoration(labelText: 'Açıklama (isteğe bağlı)'),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
        FilledButton(
          onPressed: () {
            final n = int.tryParse(m.text.trim());
            if (n == null || n <= 0) {
              bildir(c, 'Geçerli bir miktar girin.');
              return;
            }
            Navigator.pop(c, MiktarSonuc(n, a.text.trim()));
          },
          child: Text(onay),
        ),
      ],
    ),
  );
}

Future<String?> metinSor(BuildContext context, String baslik,
    {String ilk = '', String etiket = 'Ad'}) {
  final t = TextEditingController(text: ilk);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(baslik),
      content: TextField(
        controller: t,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: etiket),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
        FilledButton(
          onPressed: () {
            final s = t.text.trim();
            if (s.isEmpty) return;
            Navigator.pop(c, s);
          },
          child: const Text('Kaydet'),
        ),
      ],
    ),
  );
}

Future<bool> onayla(BuildContext context, String baslik, String metin,
    {String evet = 'Sil'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(baslik),
      content: Text(metin),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Vazgeç')),
        FilledButton(
            onPressed: () => Navigator.pop(c, true), child: Text(evet)),
      ],
    ),
  );
  return r == true;
}

/// Ürünün küçük resmi (yoksa simge).
Widget urunKucuk(Urun u, {double boyut = 48}) {
  final b = u.thumbBytes;
  return ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: SizedBox(
      width: boyut,
      height: boyut,
      child: b != null
          ? Image.memory(b, fit: BoxFit.cover, gaplessPlayback: true)
          : Container(
              color: Colors.blueGrey.shade50,
              child: Icon(Icons.inventory_2_outlined,
                  color: Colors.blueGrey.shade300),
            ),
    ),
  );
}

/// Tam boy resmi sunucudan getirir ve gösterir.
class ResimGoster extends StatefulWidget {
  final String urunId;
  final double yukseklik;
  const ResimGoster({super.key, required this.urunId, this.yukseklik = 240});

  @override
  State<ResimGoster> createState() => _ResimGosterState();
}

class _ResimGosterState extends State<ResimGoster> {
  late final Future<Uint8List?> _f = store.resimGetir(widget.urunId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _f,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return SizedBox(
              height: widget.yukseklik,
              child: const Center(child: CircularProgressIndicator()));
        }
        final b = s.data;
        if (b == null) return const SizedBox.shrink();
        return GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                backgroundColor: Colors.black,
                appBar: AppBar(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white),
                body: Center(
                    child: InteractiveViewer(child: Image.memory(b))),
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(b,
                width: double.infinity,
                height: widget.yukseklik,
                fit: BoxFit.cover),
          ),
        );
      },
    );
  }
}
