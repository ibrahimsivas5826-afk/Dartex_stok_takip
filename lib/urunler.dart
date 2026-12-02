import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'hareketler.dart';
import 'ortak.dart';
import 'store.dart';
import 'transfer.dart';
import 'yedek.dart';

// ============================================================ Ürün listesi

class UrunlerEkrani extends StatefulWidget {
  const UrunlerEkrani({super.key});

  @override
  State<UrunlerEkrani> createState() => _UrunlerEkraniState();
}

class _UrunlerEkraniState extends State<UrunlerEkrani> {
  String _ara = '';
  String _kategori = ''; // '' = hepsi
  String _depo = ''; // '' = hepsi

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        // Silinmiş kategori/depo seçili kalmasın
        if (_kategori.isNotEmpty &&
            store.kategoriler.every((k) => k.id != _kategori)) {
          _kategori = '';
        }
        if (_depo.isNotEmpty && store.depolar.every((d) => d.id != _depo)) {
          _depo = '';
        }
        final a = _ara.toLowerCase();
        final liste = store.urunler.where((u) {
          if (_kategori.isNotEmpty && u.kategori != _kategori) return false;
          // Depo seçiliyse sadece o depoya eklenmiş ürünler
          if (_depo.isNotEmpty && !u.stok.containsKey(_depo)) return false;
          if (a.isNotEmpty &&
              !u.ad.toLowerCase().contains(a) &&
              !u.kod.toLowerCase().contains(a)) {
            return false;
          }
          return true;
        }).toList();
        if (_depo.isNotEmpty) {
          // Seçili depoda stoğu olanlar üstte, stoğu 0 olanlar altta
          liste.sort((x, y) {
            final c = (y.depoda(_depo) > 0 ? 1 : 0) -
                (x.depoda(_depo) > 0 ? 1 : 0);
            return c != 0 ? c : x.ad.toLowerCase().compareTo(y.ad.toLowerCase());
          });
        }
        final toplamAdet = liste.fold<int>(
            0, (s, u) => s + (_depo.isEmpty ? u.toplam : u.depoda(_depo)));

        return Scaffold(
          appBar: AppBar(
            title: const Text('Ürünler'),
            actions: [
              IconButton(
                tooltip: 'Ürün listesi (PDF)',
                icon: const Icon(Icons.picture_as_pdf_outlined),
                onPressed: () => urunListesiOlustur(context),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const UrunFormu())),
            icon: const Icon(Icons.add),
            label: const Text('Ürün ekle'),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Ürün adı veya kodu ara',
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _ara = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: _kategori,
                        items: [
                          const DropdownMenuItem(
                              value: '', child: Text('Tüm kategoriler')),
                          ...store.kategoriler.map((k) => DropdownMenuItem(
                              value: k.id,
                              child: Text(k.ad, overflow: TextOverflow.ellipsis))),
                        ],
                        onChanged: (v) => setState(() => _kategori = v ?? ''),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: _depo,
                        items: [
                          const DropdownMenuItem(
                              value: '', child: Text('Tüm depolar')),
                          ...store.depolar.map((d) => DropdownMenuItem(
                              value: d.id,
                              child: Text(d.ad, overflow: TextOverflow.ellipsis))),
                        ],
                        onChanged: (v) => setState(() => _depo = v ?? ''),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${liste.length} ürün • toplam $toplamAdet adet',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
              Expanded(child: _govde(context, liste)),
            ],
          ),
        );
      },
    );
  }

  Widget _govde(BuildContext context, List<Urun> liste) {
    if (store.yukleniyor && store.urunler.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (store.hata != null && store.urunler.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(store.hata!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(
                  onPressed: store.yukle, child: const Text('Tekrar dene')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: store.yukle,
      child: liste.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 120),
                Center(
                    child: Text('Ürün yok.\nSağ alttaki "Ürün ekle" düğmesine basın.',
                        textAlign: TextAlign.center)),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 90),
              itemCount: liste.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final u = liste[i];
                final adet = _depo.isEmpty ? u.toplam : u.depoda(_depo);
                final dusuk = u.minstok > 0 && u.toplam <= u.minstok;
                final bos = _depo.isNotEmpty && adet <= 0;
                final alt = [
                  if (u.kategori.isNotEmpty) store.kategoriAd(u.kategori),
                  if (u.kod.isNotEmpty) u.kod,
                ].where((s) => s.isNotEmpty).join(' • ');
                return ListTile(
                  leading: urunKucuk(u),
                  title: Text(u.ad),
                  subtitle: alt.isEmpty ? null : Text(alt),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('$adet',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: dusuk
                                  ? Colors.red.shade700
                                  : (bos ? Colors.grey : null))),
                      Text(dusuk ? '${u.birim} • az' : u.birim,
                          style: TextStyle(
                              fontSize: 11,
                              color: dusuk ? Colors.red.shade700 : Colors.grey)),
                    ],
                  ),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => UrunDetay(urunId: u.id))),
                );
              },
            ),
    );
  }
}

// ============================================================== Ürün detayı

class UrunDetay extends StatelessWidget {
  final String urunId;
  const UrunDetay({super.key, required this.urunId});

  Future<void> _stok(BuildContext c, Urun u, Depo d, bool ekle) async {
    final s = await miktarSor(
        c, '${d.ad}: ${ekle ? 'Stok ekle' : 'Stok çıkar'}',
        onay: ekle ? 'Ekle' : 'Çıkar');
    if (s == null) return;
    try {
      await store.stokDegistir(u, d.id, ekle ? s.miktar : -s.miktar,
          aciklama: s.aciklama);
    } on ApiHata catch (e) {
      if (c.mounted) bildir(c, e.mesaj);
    }
  }

  Future<void> _depoyaEkle(BuildContext c, Urun u) async {
    final yok = store.depolar.where((d) => !u.stok.containsKey(d.id)).toList();
    if (yok.isEmpty) return;
    final secilen = await showModalBottomSheet<Depo>(
      context: c,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Hangi depoya eklensin?'),
            ),
            ...yok.map((d) => ListTile(
                  leading: const Icon(Icons.warehouse_outlined),
                  title: Text(d.ad),
                  onTap: () => Navigator.pop(ctx, d),
                )),
          ],
        ),
      ),
    );
    if (secilen == null || !c.mounted) return;
    await _stok(c, u, secilen, true);
  }

  Future<void> _depodanKaldir(BuildContext c, Urun u, Depo d) async {
    final adet = u.depoda(d.id);
    final ok = await onayla(
        c,
        'Depodan kaldır',
        '"${u.ad}" sadece "${d.ad}" deposundan kaldırılacak.'
        '${adet > 0 ? ' Bu depodaki $adet ${u.birim} stok düşülür ve çıkış olarak kaydedilir.' : ''}'
        ' Diğer depolardaki stok etkilenmez.',
        evet: 'Kaldır');
    if (!ok) return;
    try {
      await store.depodanKaldir(u, d.id);
    } on ApiHata catch (e) {
      if (c.mounted) bildir(c, e.mesaj);
    }
  }

  Future<void> _sil(BuildContext c, Urun u) async {
    final ok = await onayla(c, 'Ürünü tamamen sil',
        '"${u.ad}" TÜM depolardan ve tüm stok bilgisiyle birlikte silinecek. Sadece bir depodan kaldırmak için depo kartındaki çöp kutusunu kullanın. Bu işlem geri alınamaz.');
    if (!ok) return;
    try {
      await store.urunSil(u);
      if (c.mounted) Navigator.pop(c);
    } on ApiHata catch (e) {
      if (c.mounted) bildir(c, e.mesaj);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final u = store.urunBul(urunId);
        if (u == null) {
          return Scaffold(
              appBar: AppBar(),
              body: const Center(child: Text('Bu ürün artık yok.')));
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(u.ad, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Düzenle',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => UrunFormu(urun: u))),
              ),
              IconButton(
                tooltip: 'Ürünü tamamen sil (tüm depolardan)',
                icon: const Icon(Icons.delete_forever_outlined),
                onPressed: () => _sil(context, u),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (u.resim)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: ResimGoster(
                      key: ValueKey('${u.id}-${u.thumb.hashCode}'),
                      urunId: u.id),
                ),
              Text(u.ad,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  if (u.kategori.isNotEmpty)
                    Chip(
                        avatar: const Icon(Icons.category_outlined, size: 18),
                        label: Text(store.kategoriAd(u.kategori))),
                  if (u.kod.isNotEmpty)
                    Chip(
                        avatar: const Icon(Icons.qr_code_2, size: 18),
                        label: Text(u.kod)),
                ],
              ),
              if (u.aciklama.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(u.aciklama),
              ],
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Toplam stok'),
                      Text('${u.toplam} ${u.birim}',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: (u.minstok > 0 &&
                                          u.toplam <= u.minstok)
                                      ? Colors.red.shade700
                                      : null)),
                    ],
                  ),
                ),
              ),
              if (u.minstok > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 4),
                  child: Text('Minimum stok: ${u.minstok} ${u.birim}',
                      style: Theme.of(context).textTheme.bodySmall),
                ),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.history),
                  title: const Text('Bu ürünün hareketleri'),
                  subtitle:
                      const Text('Giriş, çıkış, transfer: kim, ne zaman yaptı'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => HareketlerEkrani(
                              aktif: true,
                              urunId: u.id,
                              baslik: '${u.ad} - Hareketler'))),
                ),
              ),
              const SizedBox(height: 16),
              Text('Depolardaki stok',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              if (store.depolar.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Henüz depo yok. "Depolar" sekmesinden depo ekleyin.'),
                )
              else if (!store.depolar.any((d) => u.stok.containsKey(d.id)))
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Bu ürün henüz hiçbir depoda yok. Aşağıdan bir depoya ekleyin.'),
                ),
              ...store.depolar.where((d) => u.stok.containsKey(d.id)).map((d) => Card(
                    child: ListTile(
                      title: Text(d.ad),
                      subtitle: Text('${u.depoda(d.id)} ${u.birim}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Çıkar',
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () => _stok(context, u, d, false),
                          ),
                          IconButton(
                            tooltip: 'Bu depodan kaldır',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _depodanKaldir(context, u, d),
                          ),
                          IconButton(
                            tooltip: 'Ekle',
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: () => _stok(context, u, d, true),
                          ),
                        ],
                      ),
                    ),
                  )),
              const SizedBox(height: 12),
              if (store.depolar.any((d) => !u.stok.containsKey(d.id)))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton.icon(
                    onPressed: () => _depoyaEkle(context, u),
                    icon: const Icon(Icons.add_business_outlined),
                    label: const Text('Başka bir depoya ekle'),
                  ),
                ),
              FilledButton.icon(
                onPressed: store.depolar.length < 2
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                TransferEkrani(urunId: u.id, sekme: false))),
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Başka depoya transfer et'),
              ),
              if (store.depolar.length < 2)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Transfer için en az 2 depo gerekir.',
                      style: TextStyle(color: Colors.grey)),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================= Ürün formu

class UrunFormu extends StatefulWidget {
  final Urun? urun;
  const UrunFormu({super.key, this.urun});

  @override
  State<UrunFormu> createState() => _UrunFormuState();
}

class _UrunFormuState extends State<UrunFormu> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _ad;
  late final TextEditingController _kod;
  late final TextEditingController _birim;
  late final TextEditingController _minstok;
  late final TextEditingController _aciklama;
  final _baslangicAdet = TextEditingController();
  String _kategori = '';
  String _baslangicDepo = '';
  Uint8List? _resim;
  Uint8List? _kucuk;
  bool _resimSil = false;
  bool _kaydediyor = false;

  bool get _yeni => widget.urun == null;

  @override
  void initState() {
    super.initState();
    final u = widget.urun;
    _ad = TextEditingController(text: u?.ad ?? '');
    _kod = TextEditingController(text: u?.kod ?? '');
    _birim = TextEditingController(text: u?.birim ?? 'adet');
    _minstok =
        TextEditingController(text: (u != null && u.minstok > 0) ? '${u.minstok}' : '');
    _aciklama = TextEditingController(text: u?.aciklama ?? '');
    _kategori = u?.kategori ?? '';
    if (_kategori.isNotEmpty &&
        store.kategoriler.every((k) => k.id != _kategori)) {
      _kategori = '';
    }
    if (store.depolar.isNotEmpty) _baslangicDepo = store.depolar.first.id;
  }

  @override
  void dispose() {
    _ad.dispose();
    _kod.dispose();
    _birim.dispose();
    _minstok.dispose();
    _aciklama.dispose();
    _baslangicAdet.dispose();
    super.dispose();
  }

  Future<void> _sec(ImageSource kaynak) async {
    try {
      final x = await ImagePicker().pickImage(
          source: kaynak, maxWidth: 800, maxHeight: 800, imageQuality: 65);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (!mounted) return;
      setState(() {
        _resim = b;
        _kucuk = kucukResim(b);
        _resimSil = false;
      });
    } catch (e) {
      if (mounted) bildir(context, 'Resim alınamadı: $e');
    }
  }

  Future<void> _kaydet() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _kaydediyor = true);
    try {
      final eski = widget.urun;
      final u = Urun(
        id: eski?.id ?? yeniId(),
        ad: _ad.text.trim(),
        kod: _kod.text.trim(),
        kategori: _kategori,
        birim: _birim.text.trim().isEmpty ? 'adet' : _birim.text.trim(),
        minstok: int.tryParse(_minstok.text.trim()) ?? 0,
        aciklama: _aciklama.text.trim(),
        thumb: eski?.thumb ?? '',
        resim: eski?.resim ?? false,
        stok: Map<String, int>.from(eski?.stok ?? <String, int>{}),
      );
      final baslangic = <String, int>{};
      if (_yeni && _baslangicDepo.isNotEmpty) {
        final n = int.tryParse(_baslangicAdet.text.trim()) ?? 0;
        if (n > 0) baslangic[_baslangicDepo] = n;
      }
      await store.urunKaydet(
        u,
        yeni: _yeni,
        baslangic: baslangic,
        resim: _resim,
        kucuk: _kucuk,
        resimSil: _resimSil && _resim == null,
      );
      if (mounted) Navigator.pop(context);
    } on ApiHata catch (e) {
      if (mounted) bildir(context, e.mesaj);
    } catch (e) {
      if (mounted) bildir(context, 'Kaydedilemedi: $e');
    }
    if (mounted) setState(() => _kaydediyor = false);
  }

  @override
  Widget build(BuildContext context) {
    final eski = widget.urun;
    Widget resimAlani;
    if (_resim != null) {
      resimAlani = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(_resim!,
            height: 200, width: double.infinity, fit: BoxFit.cover),
      );
    } else if (eski != null && eski.resim && !_resimSil) {
      resimAlani = ResimGoster(
          key: ValueKey('f-${eski.id}-${eski.thumb.hashCode}'),
          urunId: eski.id,
          yukseklik: 200);
    } else {
      resimAlani = Container(
        height: 120,
        decoration: BoxDecoration(
          color: Colors.blueGrey.shade50,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
            child: Icon(Icons.image_outlined,
                size: 48, color: Colors.blueGrey.shade300)),
      );
    }
    final resimVar = _resim != null || (eski != null && eski.resim && !_resimSil);

    return Scaffold(
      appBar: AppBar(title: Text(_yeni ? 'Yeni ürün' : 'Ürünü düzenle')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            resimAlani,
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _sec(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Kamera'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _sec(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galeri'),
                ),
                if (resimVar)
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _resim = null;
                      _kucuk = null;
                      _resimSil = true;
                    }),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Resmi kaldır'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _ad,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Ürün adı *'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Ürün adı gerekli' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _kod,
              decoration:
                  const InputDecoration(labelText: 'Ürün kodu / barkod'),
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Kategori'),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  isDense: true,
                  value: _kategori,
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Kategorisiz')),
                    ...store.kategoriler.map((k) =>
                        DropdownMenuItem(value: k.id, child: Text(k.ad))),
                  ],
                  onChanged: (v) => setState(() => _kategori = v ?? ''),
                ),
              ),
            ),
            if (store.kategoriler.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 4, left: 4),
                child: Text(
                    'Kategori eklemek için Ayarlar > Kategoriler bölümüne gidin.',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _birim,
                    decoration: const InputDecoration(
                        labelText: 'Birim', hintText: 'adet, koli...'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _minstok,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Minimum stok'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _aciklama,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Açıklama / not'),
            ),
            if (_yeni) ...[
              const SizedBox(height: 20),
              Text('Başlangıç stoku (isteğe bağlı)',
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              if (store.depolar.isEmpty)
                const Text(
                    'Önce "Depolar" sekmesinden bir depo ekleyin; sonra bu ürüne stok girebilirsiniz.',
                    style: TextStyle(color: Colors.grey))
              else
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: InputDecorator(
                        decoration: const InputDecoration(labelText: 'Depo'),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            isDense: true,
                            value: _baslangicDepo,
                            items: store.depolar
                                .map((d) => DropdownMenuItem(
                                    value: d.id, child: Text(d.ad)))
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _baslangicDepo = v ?? ''),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _baslangicAdet,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Adet'),
                      ),
                    ),
                  ],
                ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _kaydediyor ? null : _kaydet,
              child: _kaydediyor
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}
