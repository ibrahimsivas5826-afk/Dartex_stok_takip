import 'package:flutter/material.dart';

import 'api.dart';

class GirisEkrani extends StatefulWidget {
  final VoidCallback onTamam;
  const GirisEkrani({super.key, required this.onTamam});

  @override
  State<GirisEkrani> createState() => _GirisEkraniState();
}

class _GirisEkraniState extends State<GirisEkrani> {
  final _mail = TextEditingController();
  final _sifre = TextEditingController();
  bool _kayit = false;
  bool _mesgul = false;
  bool _dogrulamaBekliyor = false;
  String? _hata;
  String? _bilgi;

  Future<void> _gonder() async {
    final mail = _mail.text.trim();
    final sifre = _sifre.text;
    if (!mail.contains('@') || sifre.isEmpty) {
      setState(() => _hata = 'E-posta ve şifre girin.');
      return;
    }
    setState(() {
      _mesgul = true;
      _hata = null;
      _bilgi = null;
    });
    try {
      if (_kayit) {
        await Api.kayitOl(mail, sifre);
        _dogrulamaBekliyor = true;
        _kayit = false;
        _bilgi =
            '$mail adresine doğrulama e-postası gönderdik. E-postadaki bağlantıya dokunun, sonra buradan giriş yapın. (Gelmediyse spam klasörüne bakın.)';
      } else {
        final ok = await Api.girisYap(mail, sifre);
        if (ok) {
          widget.onTamam();
          return;
        }
        _dogrulamaBekliyor = true;
        _hata =
            'E-postanız henüz doğrulanmamış. Gelen kutunuzdaki doğrulama bağlantısına dokunup tekrar giriş yapın.';
      }
    } on ApiHata catch (e) {
      _hata = e.mesaj;
    } catch (e) {
      _hata = 'Beklenmeyen hata: $e';
    }
    if (mounted) setState(() => _mesgul = false);
  }

  Future<void> _tekrarMail() async {
    setState(() {
      _mesgul = true;
      _hata = null;
    });
    try {
      await Api.dogrulamaMailiGonder();
      _bilgi = 'Doğrulama e-postası tekrar gönderildi.';
    } on ApiHata catch (e) {
      _hata = e.mesaj;
    }
    if (mounted) setState(() => _mesgul = false);
  }

  @override
  Widget build(BuildContext context) {
    final renk = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: Image.asset('assets/logo.png',
                          width: 170, height: 170),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Giriş',
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(color: renk.primary)),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _mail,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'E-posta'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _sifre,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Şifre'),
                    onSubmitted: (_) => _gonder(),
                  ),
                  const SizedBox(height: 16),
                  if (_hata != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_hata!, style: TextStyle(color: renk.error)),
                    ),
                  if (_bilgi != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_bilgi!,
                          style: TextStyle(color: Colors.green.shade800)),
                    ),
                  FilledButton(
                    onPressed: _mesgul ? null : _gonder,
                    child: _mesgul
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_kayit ? 'Kayıt ol' : 'Giriş yap'),
                  ),
                  if (_dogrulamaBekliyor)
                    TextButton(
                      onPressed: _mesgul ? null : _tekrarMail,
                      child: const Text('Doğrulama e-postasını tekrar gönder'),
                    ),
                  TextButton(
                    onPressed: _mesgul
                        ? null
                        : () => setState(() {
                              _kayit = !_kayit;
                              _hata = null;
                              _bilgi = null;
                            }),
                    child: Text(_kayit
                        ? 'Hesabım var, giriş yap'
                        : 'Hesabım yok, kayıt ol'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Kayıt olup e-postanızı doğrulayınca size özel, boş bir stok alanı açılır. Verilerinizi kimse göremez.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
