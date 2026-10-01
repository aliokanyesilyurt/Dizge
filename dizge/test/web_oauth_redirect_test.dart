import 'package:dizge/data/supabase_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// W1: webde Google dönüşü sayfanın **kendi** adresine yapılmalı. Adres boş
/// giderse Supabase panelindeki "Site URL"e düşüyor ve kullanıcı yerel ya da
/// yayındaki sürüme geri dönemiyor.
void main() {
  test('kök adreste köke döner', () {
    expect(
      webOAuthRedirectOf(Uri.parse('https://dizge.vercel.app/')),
      'https://dizge.vercel.app/',
    );
  });

  test('önceki dönüşten kalan sorgu ve parça atılır', () {
    expect(
      webOAuthRedirectOf(
        Uri.parse('http://127.0.0.1:8080/?code=abc#access_token=x'),
      ),
      'http://127.0.0.1:8080/',
    );
  });

  test('alt klasörde yayınlanmışsa yol korunur', () {
    expect(
      webOAuthRedirectOf(Uri.parse('https://ornek.dev/dizge/')),
      'https://ornek.dev/dizge/',
    );
  });
}
