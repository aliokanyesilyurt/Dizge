<#
.SYNOPSIS
    Dağıtılabilir sürüm üretir: Windows klasörü (+ zip), Android APK ve/veya
    web klasörü (+ zip). Web isteğe bağlı olarak Vercel'e yüklenir.

.DESCRIPTION
    Elle `flutter build` çalıştırmakla arasındaki fark tek bir şey değil:

      * `--dart-define-from-file=env.json` **unutulmuyor**. Unutulursa
        derleme başarılı olur ama uygulama sunucusuz açılır (`AppConfig`
        boş) — yani hatasız çalışan, hesaba bağlanamayan bir sürüm. Bu,
        fark edilmesi en zor kusur.
      * Windows çıktısı yanına `dizge://` şemasını kaydeden bir betikle
        birlikte paketleniyor; onsuz Google ile giriş tarayıcıda takılı
        kalır.
      * Sürüm numarası çıktının adına yazılıyor: "hangi zip'i göndermiştim"
        sorusu bir daha sorulmuyor.

.PARAMETER Target
    `windows`, `android`, `both` (varsayılan: Windows + Android), `web` ya da
    `all` (üçü birden).

.PARAMETER Tur
    Bu sürümün türü; numarayı ona göre artırır (bkz. docs/surum-sistemi.md):
      `duzeltme`  hata düzeltmesi        1.2.3 -> 1.2.4
      `ozellik`   yeni özellik           1.2.3 -> 1.3.0
      `buyuk`     uyumu bozan değişiklik  1.2.3 -> 2.0.0
      `yok`       numaraya dokunma (aynı sürümü yeniden derlemek için)
    Yapı numarası (`+N`) `yok` dışındaki her türde bir artar.

.PARAMETER Abi
    APK'ya hangi işlemci mimarilerinin gireceği: `arm64` (varsayılan),
    `arm64+arm` ya da `hepsi`. Varsayılan 2015 sonrası her telefonu kapsar
    ve APK'yı 80,6 MiB'dan 31,1 MiB'a indirir; gerekçe aşağıda, APK'yı
    derleyen bölümün başındaki notta.

.PARAMETER Yayinla
    Web çıktısını Vercel'e yükler (`vercel deploy --prod`). Yalnız `web` ve
    `all` hedefleriyle anlamlı. İlk seferde bir kez `npx vercel login`
    gerekir.

.PARAMETER Proje
    Vercel proje adı; adres `https://<Proje>.vercel.app` olur (ad
    alınmışsa Vercel sonuna ek koyar, yükleme çıktısı gerçek adresi
    söyler). Varsayılan `dizge`.

.PARAMETER SkipTests
    Testleri atlar. Varsayılan olarak koşuyorlar: dağıtılan bir sürüm,
    kırmızı bir takımla çıkmamalı.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\surum_cikar.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\surum_cikar.ps1 -Target android

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\surum_cikar.ps1 -Target web -Yayinla
#>
[CmdletBinding()]
param(
    [ValidateSet('windows', 'android', 'both', 'web', 'all')]
    [string] $Target = 'both',
    [ValidateSet('duzeltme', 'ozellik', 'buyuk', 'yok')]
    [string] $Tur = 'yok',
    [ValidateSet('arm64', 'arm64+arm', 'hepsi')]
    [string] $Abi = 'arm64',
    [switch] $Yayinla,
    [string] $Proje = 'dizge',
    [switch] $SkipTests
)

$ErrorActionPreference = 'Stop'

if ($Yayinla -and $Target -notin @('web', 'all')) {
    Write-Error '-Yayinla yalnız -Target web ya da -Target all ile kullanılır.'
    exit 1
}

$project = Split-Path -Parent $PSScriptRoot
$env_file = Join-Path $project 'env.json'
$out = Join-Path $project 'build\surum'

if (-not (Test-Path $env_file)) {
    Write-Error @'
env.json yok. Sunucu adresi ve anahtarlar oradan geliyor; onsuz üretilen
sürüm açılır ama hiçbir hesaba bağlanamaz.

    copy env.example.json env.json

sonra içini doldur.
'@
    exit 1
}

# Sürüm numarası pubspec'ten: iki yerde tutulan bir numara er geç ayrışır.
$pubspec = Get-Content (Join-Path $project 'pubspec.yaml') -Raw
if ($pubspec -notmatch '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)') {
    Write-Error 'pubspec.yaml içinde sürüm satırı okunamadı.'
    exit 1
}
$version = $Matches[1]
$build = $Matches[2]

if ($Tur -ne 'yok') {
    $parts = $version.Split('.') | ForEach-Object { [int]$_ }
    switch ($Tur) {
        'buyuk'    { $parts = @(($parts[0] + 1), 0, 0) }
        'ozellik'  { $parts = @($parts[0], ($parts[1] + 1), 0) }
        'duzeltme' { $parts = @($parts[0], $parts[1], ($parts[2] + 1)) }
    }
    $version = $parts -join '.'
    $build = [string]([int]$build + 1)
}

# Notsuz sürüm çıkmasın (Yenilikler planı): en yeni kaydın numarası bu sürüm
# olmalı. Numara pubspec'e yazılmadan önce bakılıyor; durursa hiçbir şey
# değişmemiş olur.
$notesPath = Join-Path $project 'lib\core\release_notes.dart'
$notes = Get-Content $notesPath -Raw
if ($notes -notmatch "(?s)kReleaseNotes = \[\s*ReleaseNote\(\s*version: '([^']+)',\s*build: (\d+),") {
    Write-Error 'release_notes.dart içinde sürüm listesi okunamadı.'
    exit 1
}
if ($Matches[1] -ne $version -or $Matches[2] -ne $build) {
    Write-Error @"
Yenilikler'de bu sürümün notu yok: $version+$build.
lib\core\release_notes.dart'ta kReleaseNotes'un en üstüne bu sürümün kaydını
yaz (kNextNotes'taki maddeleri taşı), sonra yeniden çalıştır.
"@
    exit 1
}

if ($Tur -ne 'yok') {
    $pubspec = $pubspec -replace '(?m)^version:\s*\S+', "version: $version+$build"
    [System.IO.File]::WriteAllText(
        (Join-Path $project 'pubspec.yaml'),
        $pubspec,
        (New-Object System.Text.UTF8Encoding $false)
    )
    Write-Host "Sürüm artırıldı ($Tur): $version+$build" -ForegroundColor Yellow
}

# Uygulama kendi sürümünü bunlardan okur (lib/core/app_version.dart) ve
# yayındaki `surum.json` ile karşılaştırır. Flutter'ın `--build-name`i
# pubspec'ten geliyor; bu ikisi uygulamanın içinden okunabilsin diye.
$defines = @(
    "--dart-define-from-file=$env_file",
    "--dart-define=DIZGE_SURUM=$version",
    "--dart-define=DIZGE_YAPI=$build"
)

Write-Host ""
$head = "Dizge $version+$build  ·  hedef: $Target"
if ($Target -in @('android', 'both', 'all')) { $head += "  ·  abi: $Abi" }
Write-Host $head -ForegroundColor Cyan
Write-Host ""

Push-Location $project
try {
    if (-not $SkipTests) {
        Write-Host "› Testler koşuyor…" -ForegroundColor DarkGray
        flutter test
        if ($LASTEXITCODE -ne 0) {
            Write-Error 'Testler kırmızı. Sürüm çıkarılmadı.'
            exit 1
        }
    }

    New-Item -ItemType Directory -Force -Path $out | Out-Null

    if ($Target -in @('windows', 'both', 'all')) {
        Write-Host "› Windows derleniyor…" -ForegroundColor DarkGray
        flutter build windows --release @defines
        if ($LASTEXITCODE -ne 0) { exit 1 }

        $release = Join-Path $project 'build\windows\x64\runner\Release'
        $stage = Join-Path $out "Dizge-$version-windows"

        if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
        Copy-Item $release $stage -Recurse

        # Şema kaydı kullanıcının makinesinde, kurulum yerine göre yapılmalı:
        # derleme makinesindeki yolu zip'in içine gömmek, her kurulumda
        # yanlış kopyaya bağlanan bir kayıt üretirdi.
        Copy-Item (Join-Path $PSScriptRoot 'dizge_scheme.ps1') $stage
        Set-Content -Path (Join-Path $stage 'OKU-BENI.txt') -Encoding utf8 -Value @"
Dizge $version

Kurulum:
  1. Bu klasörü kalıcı bir yere çıkar (ör. C:\Program Files\Dizge).
     Klasörün tamamı gerekli — yalnız .exe'yi taşımak çalışmaz.
  2. Dizge.exe ile aç.

Google ile giriş kullanacaksan bir adım daha gerekiyor. Tarayıcı, girişi
bitirince adresi uygulamaya geri vermek zorunda; Windows'un bu bağlantıyı
tanıması için tek seferlik bir kayıt şart:

     powershell -ExecutionPolicy Bypass -File dizge_scheme.ps1

Kaydı silmek için aynı komuta -Unregister ekle.

Uygulama imzalanmamış: Windows ilk açılışta "bilinmeyen yayımcı" uyarısı
gösterebilir. "Daha fazla bilgi" › "Yine de çalıştır" ile geçilir.
"@

        $zip = Join-Path $out "Dizge-$version-windows.zip"
        if (Test-Path $zip) { Remove-Item $zip -Force }
        Compress-Archive -Path "$stage\*" -DestinationPath $zip

        Write-Host "  ✓ $zip" -ForegroundColor Green
    }

    if ($Target -in @('android', 'both', 'all')) {
        Write-Host "› Android APK derleniyor…" -ForegroundColor DarkGray

        if (-not (Test-Path (Join-Path $project 'android\key.properties'))) {
            Write-Host ""
            Write-Host "  UYARI · key.properties yok: APK hata ayıklama anahtarıyla" -ForegroundColor Yellow
            Write-Host "  imzalanacak. Kurulur ve çalışır, ama gerçek anahtarla" -ForegroundColor Yellow
            Write-Host "  imzalanmış bir sürüme sonradan güncellenemez." -ForegroundColor Yellow
            Write-Host "  Bkz. android/key.properties.example" -ForegroundColor Yellow
            Write-Host ""
        }

        # `--split-per-abi` değil, hâlâ tek APK: yandan yükleme için tek
        # dosya göndermek, karşı tarafa "telefonun hangi işlemciyi
        # kullanıyor" diye sormaktan iyi. Mağazaya çıkılırsa orada app
        # bundle var. Değişen, o tek dosyanın **neyi taşıdığı**.
        #
        # Üç mimarili APK 80,6 MiB'dı ve bunun 76'sı yerel kitaplıktı. En
        # büyük dilim x86_64'tü (28,9 MiB) — yalnız emülatörlerin kullandığı,
        # yandan yüklenen hiçbir telefonda çalışmayan mimari. ML Kit'in
        # `libdigitalink.so`'su bedeli üçe katlıyordu: 8,4 + 6,6 + 4,3 MiB.
        #
        # Varsayılan `arm64` 2015 sonrası her telefonu kapsıyor. Elde 32-bit
        # bir cihaz varsa APK kurulmaz ve Android nedenini söylemez, yalnız
        # "uygulama yüklenmedi" der. Karşılığı tek bayrak: `-Abi arm64+arm`.
        $platforms = switch ($Abi) {
            'arm64'     { 'android-arm64' }
            'arm64+arm' { 'android-arm,android-arm64' }
            'hepsi'     { $null }
        }

        $apk_args = @('build', 'apk', '--release') + $defines
        if ($platforms) { $apk_args += "--target-platform=$platforms" }

        flutter @apk_args
        if ($LASTEXITCODE -ne 0) { exit 1 }

        $apk = Join-Path $project 'build\app\outputs\flutter-apk\app-release.apk'

        # ABI adı dosya adına giriyor: aynı sürümün iki farklı kapsamlı
        # APK'sı üretilebiliyor ve "hangisini göndermiştim" sorusu yalnız
        # ada bakarak yanıtlanabilmeli.
        $dest = Join-Path $out "Dizge-$version-$build-$Abi.apk"
        Copy-Item $apk $dest -Force

        $mb = [math]::Round((Get-Item $dest).Length / 1MB, 1)
        Write-Host "  ✓ $dest  ·  $mb MiB" -ForegroundColor Green
    }

    if ($Target -in @('web', 'all')) {
        Write-Host "› Web derleniyor…" -ForegroundColor DarkGray
        flutter build web --release @defines
        if ($LASTEXITCODE -ne 0) { exit 1 }

        $web = Join-Path $project 'build\web'
        $stage = Join-Path $out "Dizge-$version-web"
        if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
        Copy-Item $web $stage -Recurse

        # Zip, yayındaki sürümün yedeği: bir yükleme bozulursa aynı klasör
        # elle yeniden yüklenebilsin.
        $zip = Join-Path $out "Dizge-$version-web.zip"
        if (Test-Path $zip) { Remove-Item $zip -Force }
        Compress-Archive -Path "$stage\*" -DestinationPath $zip
        Write-Host "  ✓ $zip" -ForegroundColor Green

        if ($Yayinla) {
            Write-Host "› Vercel'e yükleniyor ($Proje)…" -ForegroundColor DarkGray
            # Yükleme her seferinde aynı klasörden: Vercel projeyi klasörün
            # içindeki `.vercel` bağıyla tanıyor, ilk yüklemede de projeye
            # klasörün adını veriyor. Sürüm adlı klasörden yüklense her
            # sürüm yeni bir proje (ve yeni bir adres) açardı.
            $publish = Join-Path $project "build\yayin\$Proje"
            if (Test-Path $publish) {
                Get-ChildItem $publish -Force |
                    Where-Object Name -ne '.vercel' |
                    Remove-Item -Recurse -Force
            }
            else {
                New-Item -ItemType Directory -Force -Path $publish | Out-Null
            }
            Copy-Item "$stage\*" $publish -Recurse

            # İndirme dosyaları ve `surum.json`: uygulamalar yeni sürümü
            # buradan öğrenip indiriyor. Yalnız bu çalıştırmada derlenen
            # dosyalar konur; derlenmeyen hedefin bağlantısı boş kalır ve
            # uygulama o platformda indirme önermez.
            $indir = Join-Path $publish 'indir'
            New-Item -ItemType Directory -Force -Path $indir | Out-Null
            $info = [ordered]@{
                surum   = $version
                yapi    = [int]$build
                tarih   = (Get-Date -Format 'yyyy-MM-dd')
                apk     = ''
                windows = ''
            }
            $apkOut = Join-Path $out "Dizge-$version-$build-$Abi.apk"
            if ($Target -eq 'all' -and (Test-Path $apkOut)) {
                Copy-Item $apkOut (Join-Path $indir 'dizge.apk') -Force
                $info.apk = 'indir/dizge.apk'
            }
            $winOut = Join-Path $out "Dizge-$version-windows.zip"
            if ($Target -eq 'all' -and (Test-Path $winOut)) {
                Copy-Item $winOut (Join-Path $indir 'dizge-windows.zip') -Force
                $info.windows = 'indir/dizge-windows.zip'
            }
            $json = $info | ConvertTo-Json
            [System.IO.File]::WriteAllText(
                (Join-Path $publish 'surum.json'),
                $json,
                (New-Object System.Text.UTF8Encoding $false)
            )
            $apkLink = if ($info.apk) { "<li><a href=""dizge.apk"">Android (APK)</a></li>" } else { '' }
            $winLink = if ($info.windows) { "<li><a href=""dizge-windows.zip"">Windows (zip)</a></li>" } else { '' }
            $page = @"
<!doctype html>
<html lang="tr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Dizge indir</title>
<style>body{font-family:system-ui,sans-serif;max-width:32rem;margin:3rem auto;padding:0 1rem;background:#0b0d12;color:#e7e9ee}a{color:#22d3ee}li{margin:.6rem 0}</style>
</head><body>
<h1>Dizge $version</h1>
<p>Yapı $build &middot; $($info.tarih)</p>
<ul>$apkLink$winLink<li><a href="/">Tarayıcıda aç</a></li></ul>
<p>Android: indirdikten sonra dosyayı aç, "bilinmeyen kaynak" iznini ver. Var olan Dizge'nin üstüne kurulur, veriler kalır.</p>
<p>Windows: zip'i eski klasörün üstüne çıkar.</p>
</body></html>
"@
            [System.IO.File]::WriteAllText(
                (Join-Path $indir 'index.html'),
                $page,
                (New-Object System.Text.UTF8Encoding $false)
            )

            # `vercel link` klasöre jetonlu bir .env.local bırakıyor (12 Aralık);
            # yayına girmesin.
            Remove-Item (Join-Path $publish '.env.local') -Force -ErrorAction SilentlyContinue
            npx --yes vercel deploy $publish --prod --yes
            if ($LASTEXITCODE -ne 0) {
                # Vercel CLI arada bir geçici hata veriyor (7 Ekim: "Not
                # authorized" + EPIPE, ikinci denemede geçti). Bir kez daha.
                Write-Host "  Yükleme başarısız, bir kez daha deneniyor…" -ForegroundColor Yellow
                npx --yes vercel deploy $publish --prod --yes
            }
            if ($LASTEXITCODE -ne 0) {
                Write-Error @'
Yükleme başarısız. İlk seferse önce giriş yap:

    npx vercel login
'@
                exit 1
            }
            Write-Host "  ✓ Yayında. Adres yukarıdaki çıktıda (Aliased/Production)." -ForegroundColor Green
        }
    }
}
finally {
    Pop-Location
}

Write-Host ""
Write-Host "Bitti: $out" -ForegroundColor Cyan
