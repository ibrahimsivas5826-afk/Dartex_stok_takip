import 'package:flutter/material.dart';

import 'api.dart';
import 'config.dart';
import 'ortak.dart';
import 'store.dart';
import 'yedek.dart';

class AyarlarEkrani extends StatelessWidget {
  final Future<void> Function() onCikis;
  const AyarlarEkrani({super.key, required this.onCikis});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(Api.email),
            subtitle: Text(Api.personel ? 'Personel hesabı' : 'Giriş yapılan hesap'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const Text('Kategoriler'),
            subtitle: const Text('Ürün kategorilerini ekle, düzenle, sil'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const KategoriEkrani())),
          ),
          if (Api.email == anaHesapEposta)
            ListTile(
              leading: const Icon(Icons.group_outlined),
              title: const Text('Yöneticiler'),
              subtitle: const Text('Yeni yönetici ekle (her yöneticinin stoku sıfırdan ve ayrı)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const KullanicilarEkrani())),
            ),
          if (!Api.personel)
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Personel'),
              subtitle: const Text('Benim stokumu kullanacak kişiler'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const PersonelEkrani())),
            ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Ürün listesi oluştur (PDF)'),
            subtitle: const Text('Tüm ürünleri stok sayılarıyla PDF olarak kaydeder'),
            onTap: () => urunListesiOlustur(context),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_download_outlined),
            title: const Text('Yedekle'),
            subtitle: const Text('Tüm veriyi (resimler dahil) dosya olarak kaydeder'),
            onTap: () => yedekle(context),
          ),
          ListTile(
            leading: const Icon(Icons.refresh),
            title: const Text('Verileri yenile'),
            onTap: () {
              store.yukle();
              bildir(context, 'Yenileniyor...');
            },
          ),
          const Divider(),
          if (!Api.personel)
            ListTile(
              leading: Icon(Icons.restart_alt, color: Colors.red.shade700),
              title: Text('Fabrika ayarlarına dön',
                  style: TextStyle(color: Colors.red.shade700)),
              subtitle: const Text('Bu hesaptaki tüm ürün, depo, kategori ve hareketleri siler'),
              onTap: () => _fabrika(context),
            ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Çıkış yap'),
            onTap: () async {
              final ok = await onayla(
                  context, 'Çıkış', 'Hesaptan çıkış yapılsın mı?',
                  evet: 'Çıkış yap');
              if (ok) await onCikis();
            },
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.code),
            title: Text('Geliştirici'),
            subtitle: Text('Numan Akyıldız'),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text('Dartex Stok Takip  v$uygulamaSurumu',
                style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Future<void> _fabrika(BuildContext c) async {
    final ok = await onayla(
        c,
        'Fabrika ayarlarına dön',
        'Bu işlem sizin hesabınızdaki bütün ürünleri, depoları, kategorileri, resimleri ve hareket kayıtlarını kalıcı olarak siler. Geri alınamaz. Diğer kullanıcıların verisi etkilenmez.',
        evet: 'Devam');
    if (!ok || !c.mounted) return;
    final yazi = await metinSor(c, 'Onay', etiket: 'Onaylamak için SIFIRLA yazın');
    if (yazi == null || yazi.trim().toUpperCase() != 'SIFIRLA') {
      if (c.mounted && yazi != null) bildir(c, 'Yanlış yazıldı, işlem iptal edildi.');
      return;
    }
    try {
      if (c.mounted) bildir(c, 'Siliniyor, lütfen bekleyin...');
      await store.fabrikaAyarlari();
      if (c.mounted) bildir(c, 'Fabrika ayarlarına dönüldü. Tüm veriler silindi.');
    } on ApiHata catch (e) {
      if (c.mounted) bildir(c, e.mesaj);
    }
  }
}

// ============================================================== Kategoriler

class KategoriEkrani extends StatelessWidget {
  const KategoriEkrani({super.key});

  Future<void> _ekle(BuildContext c) async {
    final ad = await metinSor(c, 'Yeni kategori', etiket: 'Kategori adı');
    if (ad == null) return;
    try {
      await store.kategoriEkle(ad);
    } on ApiHata catch (e) {
      if (c.mounted) bildir(c, e.mesaj);
    }
  }

  Future<void> _adDegistir(BuildContext c, Kategori k) async {
    final ad = await metinSor(c, 'Kategori adını değiştir',
        ilk: k.ad, etiket: 'Kategori adı');
    if (ad == null) return;
    try {
      await store.kategoriAdDegistir(k, ad);
    } on ApiHata catch (e) {
      if (c.mounted) bildir(c, e.mesaj);
    }
  }

  Future<void> _sil(BuildContext c, Kategori k) async {
    final ok = await onayla(c, 'Kategoriyi sil', '"${k.ad}" kategorisi silinecek.');
    if (!ok) return;
    try {
      await store.kategoriSil(k);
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
          appBar: AppBar(title: const Text('Kategoriler')),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _ekle(context),
            icon: const Icon(Icons.add),
            label: const Text('Yeni kategori'),
          ),
          body: store.kategoriler.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                        'Henüz kategori yok.\n"Yeni kategori" düğmesiyle ekleyin.',
                        textAlign: TextAlign.center),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 90),
                  itemCount: store.kategoriler.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final k = store.kategoriler[i];
                    final n =
                        store.urunler.where((u) => u.kategori == k.id).length;
                    return ListTile(
                      leading: const Icon(Icons.category_outlined),
                      title: Text(k.ad),
                      subtitle: Text('$n ürün'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _adDegistir(context, k),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _sil(context, k),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

// ============================================================== Kullanıcılar

class KullanicilarEkrani extends StatefulWidget {
  const KullanicilarEkrani({super.key});

  @override
  State<KullanicilarEkrani> createState() => _KullanicilarEkraniState();
}

class _KullanicilarEkraniState extends State<KullanicilarEkrani> {
  late Future<List<Map<String, dynamic>>> _f = store.izinliListele();

  void _yenile() => setState(() => _f = store.izinliListele());

  Future<void> _ekle() async {
    final e = await metinSor(context, 'Yönetici ekle',
        etiket: 'E-posta adresi');
    if (e == null) return;
    if (!e.contains('@')) {
      if (mounted) bildir(context, 'Geçerli bir e-posta girin.');
      return;
    }
    try {
      await store.izinliEkle(e);
      _yenile();
    } on ApiHata catch (x) {
      if (mounted) bildir(context, x.mesaj);
    }
  }

  Future<void> _sil(Map<String, dynamic> k) async {
    final mail = k['eposta'] as String;
    if (mail == Api.email) {
      bildir(context, 'Kendi yetkinizi kaldıramazsınız.');
      return;
    }
    final ok = await onayla(
        context, 'Yetkiyi kaldır', '$mail artık uygulamaya giremeyecek. Stok verisi silinmez; tekrar eklerseniz aynen geri gelir.',
        evet: 'Kaldır');
    if (!ok) return;
    try {
      await store.izinliSil(k['id'] as String);
      _yenile();
    } on ApiHata catch (x) {
      if (mounted) bildir(context, x.mesaj);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Yöneticiler')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ekle,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Yönetici ekle'),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _f,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (s.hasError) {
            return Center(child: Text('${s.error}'));
          }
          final l = s.data ?? [];
          return ListView(
            padding: const EdgeInsets.only(bottom: 90),
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'Buraya e-postasını eklediğiniz kişi yönetici olur: uygulamada o e-postayla kayıt olup e-postasını doğrulayınca SIFIRDAN, kendine ait boş bir stok alanı açılır (kendi ürünleri, depoları, kategorileri, hareketleri). Yöneticiler birbirinin verisini göremez.',
                    style: TextStyle(color: Colors.grey)),
              ),
              ...l.map((k) => ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(k['eposta'] as String),
                    subtitle: (k['eposta'] == anaHesapEposta) ? const Text('Ana yönetici') : null,
                    trailing: IconButton(
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () => _sil(k),
                    ),
                  )),
            ],
          );
        },
      ),
    );
  }
}


// ============================================================== Personel

class PersonelEkrani extends StatefulWidget {
  const PersonelEkrani({super.key});

  @override
  State<PersonelEkrani> createState() => _PersonelEkraniState();
}

class _PersonelEkraniState extends State<PersonelEkrani> {
  late Future<List<String>> _f = store.personelListele();

  void _yenile() => setState(() => _f = store.personelListele());

  Future<void> _ekle() async {
    final e = await metinSor(context, 'Personel ekle', etiket: 'E-posta adresi');
    if (e == null) return;
    if (!e.contains('@')) {
      if (mounted) bildir(context, 'Geçerli bir e-posta girin.');
      return;
    }
    try {
      await store.personelEkle(e);
      _yenile();
    } on ApiHata catch (x) {
      if (!mounted) return;
      bildir(
          context,
          x.kod == 403
              ? 'Eklenemedi. Bu e-posta başka bir yöneticiye bağlı olabilir.'
              : x.mesaj);
    }
  }

  Future<void> _sil(String mail) async {
    final ok = await onayla(context, 'Personeli kaldır',
        '$mail artık stoklarınıza giremeyecek. Girdiği hareket kayıtları silinmez.',
        evet: 'Kaldır');
    if (!ok) return;
    try {
      await store.personelSil(mail);
      _yenile();
    } on ApiHata catch (x) {
      if (mounted) bildir(context, x.mesaj);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Personel')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ekle,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Personel ekle'),
      ),
      body: FutureBuilder<List<String>>(
        future: _f,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (s.hasError) {
            return Center(child: Text('${s.error}'));
          }
          final l = s.data ?? [];
          return ListView(
            padding: const EdgeInsets.only(bottom: 90),
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'Buraya e-postasını eklediğiniz kişi, uygulamada o e-postayla kayıt olup e-postasını doğrulayınca SİZİN stok alanınızı kullanır: aynı ürünleri, depoları ve hareketleri görür; ürün ekleyip çıkış/transfer yapabilir. Yönetici ekleyemez, personel ekleyemez ve fabrika ayarına dönemez.',
                    style: TextStyle(color: Colors.grey)),
              ),
              if (l.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('Henüz personel yok.')),
                ),
              ...l.map((m) => ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(m),
                    trailing: IconButton(
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () => _sil(m),
                    ),
                  )),
            ],
          );
        },
      ),
    );
  }
}
