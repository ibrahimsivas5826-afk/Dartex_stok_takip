import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'api.dart';
import 'ortak.dart';
import 'store.dart';

String _iki(int n) => n.toString().padLeft(2, '0');

String _dosyaZamani() {
  final d = DateTime.now();
  return '${d.year}${_iki(d.month)}${_iki(d.day)}-${_iki(d.hour)}${_iki(d.minute)}';
}

Future<void> _kaydet(BuildContext c, Uint8List veri, String ad) async {
  final yol = await FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(data: veri, fileName: ad));
  if (c.mounted) {
    bildir(c, yol == null ? 'Kaydetme iptal edildi.' : 'Kaydedildi: $ad');
  }
}

// ================================================================ PDF liste

Future<Uint8List> _urunListesiPdf() async {
  final font =
      pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
  final kalin =
      pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
  final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: font, bold: kalin));

  final depolar = store.depolar;
  final urunler = store.urunler;

  pw.Widget hucre(String t, {bool baslik = false, bool sag = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(4),
      child: pw.Text(
        t,
        textAlign: sag ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 9,
          fontWeight: baslik ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  final satirlar = <pw.TableRow>[
    pw.TableRow(
      repeat: true,
      decoration: const pw.BoxDecoration(color: PdfColors.grey300),
      children: [
        hucre('No', baslik: true),
        hucre('Ürün', baslik: true),
        hucre('Kod', baslik: true),
        hucre('Kategori', baslik: true),
        hucre('Depolardaki stok', baslik: true),
        hucre('Toplam', baslik: true, sag: true),
      ],
    ),
  ];
  var toplamAdet = 0;
  for (var i = 0; i < urunler.length; i++) {
    final u = urunler[i];
    toplamAdet += u.toplam;
    final depoMetni = depolar
        .where((d) => u.depoda(d.id) > 0)
        .map((d) => '${d.ad}: ${u.depoda(d.id)}')
        .join('\n');
    satirlar.add(pw.TableRow(children: [
      hucre('${i + 1}'),
      hucre(u.ad),
      hucre(u.kod),
      hucre(store.kategoriAd(u.kategori)),
      hucre(depoMetni.isEmpty ? '-' : depoMetni),
      hucre('${u.toplam} ${u.birim}', sag: true),
    ]));
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (ctx) => [
        pw.Text('Dartex Stok Takip - Ürün Listesi',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text('Tarih: ${tarihYaz(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 10),
        pw.Table(
          border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey600),
          columnWidths: {
            0: const pw.FixedColumnWidth(26),
            1: const pw.FlexColumnWidth(3),
            2: const pw.FlexColumnWidth(1.6),
            3: const pw.FlexColumnWidth(1.6),
            4: const pw.FlexColumnWidth(3),
            5: const pw.FixedColumnWidth(54),
          },
          children: satirlar,
        ),
        pw.SizedBox(height: 10),
        pw.Text(
            'Toplam: ${urunler.length} çeşit ürün, $toplamAdet adet stok',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
      ],
    ),
  );
  return Uint8List.fromList(await doc.save());
}

Future<void> urunListesiOlustur(BuildContext c) async {
  try {
    bildir(c, 'Liste hazırlanıyor...');
    await store.yukle(); // güncel stok
    if (store.hata != null) throw ApiHata(store.hata!);
    final b = await _urunListesiPdf();
    if (!c.mounted) return;
    await _kaydet(c, b, 'dartex-urun-listesi-${_dosyaZamani()}.pdf');
  } on ApiHata catch (e) {
    if (c.mounted) bildir(c, e.mesaj);
  } catch (e) {
    if (c.mounted) bildir(c, 'Liste oluşturulamadı: $e');
  }
}

// ==================================================================== Yedek

Object? _jsonDonustur(Object? o) {
  if (o is DateTime) return o.toUtc().toIso8601String();
  return o.toString();
}

Future<void> yedekle(BuildContext c) async {
  try {
    bildir(c, 'Yedek hazırlanıyor, resimler dahil. Lütfen bekleyin...');
    await store.yukle();
    if (store.hata != null) throw ApiHata(store.hata!);

    final urunler = <Map<String, dynamic>>[];
    for (final u in store.urunler) {
      String resimVeri = '';
      if (u.resim) {
        final b = await store.resimGetir(u.id);
        if (b != null) resimVeri = base64Encode(b);
      }
      urunler.add({
        'id': u.id,
        'ad': u.ad,
        'kod': u.kod,
        'kategori': u.kategori,
        'birim': u.birim,
        'minstok': u.minstok,
        'aciklama': u.aciklama,
        'stok': u.stok,
        'thumb': u.thumb,
        'resimVeri': resimVeri,
      });
    }
    final hareketler = await Api.liste('hareketler');
    final veri = {
      'uygulama': 'Dartex Stok Takip',
      'yedekTarihi': DateTime.now(),
      'kategoriler':
          store.kategoriler.map((k) => {'id': k.id, 'ad': k.ad}).toList(),
      'depolar': store.depolar.map((d) => {'id': d.id, 'ad': d.ad}).toList(),
      'urunler': urunler,
      'hareketler': hareketler,
    };
    final bytes = Uint8List.fromList(
        utf8.encode(jsonEncode(veri, toEncodable: _jsonDonustur)));
    if (!c.mounted) return;
    await _kaydet(c, bytes, 'dartex-stok-yedek-${_dosyaZamani()}.json');
  } on ApiHata catch (e) {
    if (c.mounted) bildir(c, e.mesaj);
  } catch (e) {
    if (c.mounted) bildir(c, 'Yedek alınamadı: $e');
  }
}
