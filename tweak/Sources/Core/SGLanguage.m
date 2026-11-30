#import "SGLanguage.h"
#import "Core/SGPrefs.h"

NSString *const SGKeyLanguage = @"language";

// Keyed by the English the pages are written in, so a missing entry shows that English rather than nothing.
static NSDictionary<NSString *, NSString *> *sgJapanese(void) {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = @{
            // pages
            @"PwEevee settings": @"PwEevee 設定",
            @"Player": @"プレーヤー",
            @"Lyrics": @"歌詞",
            @"Appearance": @"外観",
            @"Experimental": @"実験的機能",
            @"Misc": @"その他",
            @"Maintenance": @"メンテナンス",
            @"Contributors": @"貢献者",
            @"Settings backup": @"設定のバックアップ",
            @"About": @"情報",
            @"Advanced": @"詳細",
            // sections
            @"Playback": @"再生",
            @"Interface": @"インターフェース",
            @"Extras": @"その他",
            @"Browsing": @"ブラウジング",
            @"Covers": @"カバー",
            @"Display": @"表示",
            @"Lossless": @"ロスレス",
            @"Back up": @"バックアップ",
            @"Backup": @"バックアップ",
            @"Reset": @"リセット",
            @"Read first": @"最初にお読みください",
            @"What it holds": @"内容",
            @"Not reset here": @"ここではリセットされません",
            @"Ported from Chroma": @"Chroma から移植",
            @"Ported so far": @"移植済み",
            @"Still to port": @"移植待ち",
            @"Regular Spotify Mode": @"通常の Spotify モード",
            // rows
            @"App icon": @"アプリアイコン",
            @"Gestures": @"ジェスチャー",
            @"Device logs": @"デバイスログ",
            @"Now playing": @"再生中",
            @"Now playing bar": @"再生バー",
            @"Queue & devices": @"キューとデバイス",
            @"Blocked artists": @"ブロックしたアーティスト",
            @"Downloads": @"ダウンロード",
            @"Audio effects": @"オーディオエフェクト",
            @"Audio presets": @"オーディオプリセット",
            @"AutoMix": @"オートミックス",
            @"Live Activity": @"ライブアクティビティ",
            @"Listening stats": @"再生統計",
            @"AirPods gestures": @"AirPods ジェスチャー",
            @"Vibrations": @"振動",
            @"Home & Library": @"ホームとライブラリ",
            @"Navbar": @"ナビゲーションバー",
            @"Lock Screen": @"ロック画面",
            @"Albums": @"アルバム",
            @"Artists": @"アーティスト",
            @"Karaoke": @"カラオケ",
            @"Labs": @"ラボ",
            @"Other mods": @"他の Mod",
            @"All flags": @"すべてのフラグ",
            @"Check for updates": @"アップデートを確認",
            @"All releases": @"すべてのリリース",
            @"Every build, on GitHub": @"すべてのビルド（GitHub）",
            @"PwEevee update available": @"PwEevee のアップデートがあります",
            @"Tap to view the latest release": @"タップして最新リリースを表示",
            @"Hide the lock screen alert": @"ロック画面の通知を隠す",
            @"Hide the notice that this build cannot be opened from the lock screen":
                @"このビルドがロック画面から開けない旨の通知を隠します",
            @"Premium, ads & privacy": @"プレミアム・広告・プライバシー",
            @"Developer tools": @"開発者ツール",
            @"Chroma ports": @"Chroma 移植",
            @"Animated covers everywhere": @"すべての画面でアニメーションカバー",
            @"Chroma port": @"Chroma 移植",
            @"Clear Cache": @"キャッシュを消去",
            @"Disable All PwEevee Tweaks": @"PwEevee の変更をすべて無効化",
            @"Export settings": @"設定を書き出す",
            @"Full Data Reset": @"全データをリセット",
            @"Import settings": @"設定を読み込む",
            @"Imported fonts & effects": @"読み込んだフォントとエフェクト",
            @"Landscape lyrics": @"横向きの歌詞",
            @"Latest release": @"最新リリース",
            @"Update channel": @"アップデートチャンネル",
            @"Only this channel's releases are offered": @"このチャンネルのリリースだけを表示します",
            @"Alerts": @"お知らせ",
            @"Important notices from the PwEevee team": @"PwEevee チームからの重要なお知らせ",
            @"Update feed": @"アップデート情報",
            @"Tap to check GitHub again": @"タップして GitHub を再確認",
            @"Stable": @"安定版",
            @"Nightly": @"ナイトリー",
            @"Alpha": @"アルファ",
            @"Lossless files": @"ロスレスファイル",
            @"Mode in effect": @"適用中のモード",
            @"Preferences in this build": @"このビルドの設定",
            @"Redesigned UI": @"新しいデザイン",
            @"Report by email": @"メールで報告",
            @"Report on GitHub": @"GitHub で報告",
            @"Reset All PwEevee Settings": @"PwEevee の設定をすべてリセット",
            @"Sidebar badge text": @"サイドバーのバッジ文字",
            @"Sign Spotify again soon": @"Spotify の再署名が必要です",
            @"Signed until": @"署名の有効期限",
            @"Spotify account & session": @"Spotify のアカウントとセッション",
            @"Spotify downloads": @"Spotify のダウンロード",
            @"The lock screen cannot open Spotify": @"ロック画面から Spotify を開けません",
            @"The repository": @"リポジトリ",
            @"Upcoming concerts": @"今後のライブ",
            @"Version": @"バージョン",
            @"Welcome tour": @"ようこそツアー",
            @"Your audio presets": @"オーディオプリセット",
            @"Language": @"言語",
            @"System": @"システム",
            @"English": @"英語",
            @"The language of these pages; System follows the phone": @"この画面の言語。システムは本体の設定に従います",
            @"Changes apply after you restart Spotify.": @"変更は Spotify を再起動すると反映されます。",
            // the words every page shares
            @"None": @"なし",
            @"Off": @"オフ",
            @"On": @"オン",
            @"Cancel": @"キャンセル",
            @"Done": @"完了",
            @"Back": @"戻る",
            @"Search": @"検索",
            @"Copy": @"コピー",
            @"Spotify Free": @"Spotify 無料",
        };
    });
    return table;
}

// The same keys as the Japanese table. Where the merged Turkish PR (fatalpsd's #5, 1,508 entries for the old
// source/ tree) still has the exact English, its native wording is used; format strings are left out because this
// layer pastes text into labels rather than filling patterns.
static NSDictionary<NSString *, NSString *> *sgTurkish(void) {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = @{
            @"About": @"Hakkında",
            @"Advanced": @"Gelişmiş",
            @"AirPods gestures": @"AirPods hareketleri",
            @"Albums": @"Albümler",
            @"All flags": @"Tüm bayraklar",
            @"All releases": @"Tüm sürümler",
            @"Animated covers everywhere": @"Her yerde animasyonlu kapaklar",
            @"App icon": @"Uygulama simgesi",
            @"Appearance": @"Görünüm",
            @"Artists": @"Sanatçılar",
            @"Audio effects": @"Ses efektleri",
            @"Audio presets": @"Ses ön ayarları",
            @"AutoMix": @"AutoMix",
            @"Back": @"Geri",
            @"Back up": @"Yedekle",
            @"Backup": @"Yedek",
            @"Blocked artists": @"Engellenen sanatçılar",
            @"Browsing": @"Göz atılıyor",
            @"Cancel": @"İptal",
            @"Changes apply after you restart Spotify.": @"Değişiklikler Spotify'ı yeniden başlattıktan sonra uygulanır.",
            @"Check for updates": @"Güncellemeleri denetle",
            @"Chroma port": @"Chroma uyarlaması",
            @"Chroma ports": @"Chroma uyarlamaları",
            @"Clear Cache": @"Önbelleği temizle",
            @"Contributors": @"Katkıda bulunanlar",
            @"Copy": @"Kopyala",
            @"Covers": @"Kapaklar",
            @"Developer tools": @"Geliştirici araçları",
            @"Device logs": @"Cihaz günlükleri",
            @"Disable All PwEevee Tweaks": @"Tüm PwEevee değişikliklerini kapat",
            @"Display": @"Ekran",
            @"Done": @"Bitti",
            @"Downloads": @"İndirilenler",
            @"Every build, on GitHub": @"Tüm derlemeler, GitHub'da",
            @"Experimental": @"Deneysel",
            @"Export settings": @"Ayarları dışa aktar",
            @"Extras": @"Ekstralar",
            @"Full Data Reset": @"Tüm verileri sıfırla",
            @"Gestures": @"Hareketler",
            @"Hide the lock screen alert": @"Kilit ekranı uyarısını gizle",
            @"Hide the notice that this build cannot be opened from the lock screen": @"Bu sürümün kilit ekranından açılamayacağı bildirimini gizle",
            @"Home & Library": @"Ana sayfa ve Kitaplık",
            @"Import settings": @"Ayarları içe aktar",
            @"Imported fonts & effects": @"İçe aktarılan yazı tipleri ve efektler",
            @"Interface": @"Arayüz",
            @"Karaoke": @"Karaoke",
            @"Labs": @"Laboratuvar",
            @"Landscape lyrics": @"Yatay şarkı sözleri",
            @"Language": @"Dil",
            @"Latest release": @"En son sürüm",
            @"Update channel": @"Güncelleme kanalı",
            @"Only this channel's releases are offered": @"Yalnızca bu kanalın sürümleri sunulur",
            @"Alerts": @"Uyarılar",
            @"Important notices from the PwEevee team": @"PwEevee ekibinden önemli bildirimler",
            @"Update feed": @"Güncelleme akışı",
            @"Tap to check GitHub again": @"GitHub'ı yeniden denetlemek için dokun",
            @"Stable": @"Kararlı",
            @"Nightly": @"Gecelik",
            @"Alpha": @"Alfa",
            @"Listening stats": @"Dinleme istatistikleri",
            @"Live Activity": @"Canlı Etkinlik",
            @"Lock Screen": @"Kilit Ekranı",
            @"Lossless": @"Kayıpsız",
            @"Lossless files": @"Kayıpsız dosyalar",
            @"Lyrics": @"Şarkı sözleri",
            @"Maintenance": @"Bakım",
            @"Misc": @"Diğer",
            @"Mode in effect": @"Etkin mod",
            @"Navbar": @"Gezinme çubuğu",
            @"None": @"Yok",
            @"Not reset here": @"Burada sıfırlanmaz",
            @"Now playing": @"Şimdi çalınan",
            @"Now playing bar": @"Şimdi çalınan çubuğu",
            @"Off": @"Kapalı",
            @"On": @"Açık",
            @"Other mods": @"Diğer modlar",
            @"Playback": @"Oynatma",
            @"Player": @"Oynatıcı",
            @"Ported from Chroma": @"Chroma'dan uyarlandı",
            @"Ported so far": @"Şimdiye kadar uyarlananlar",
            @"Preferences in this build": @"Bu derlemedeki tercihler",
            @"Premium, ads & privacy": @"Premium, reklamlar ve gizlilik",
            @"PwEevee settings": @"PwEevee ayarları",
            @"PwEevee update available": @"PwEevee güncellemesi mevcut",
            @"Queue & devices": @"Sıra ve cihazlar",
            @"Read first": @"Önce bunu okuyun",
            @"Redesigned UI": @"Yeni arayüz",
            @"Regular Spotify Mode": @"Normal Spotify modu",
            @"Report by email": @"E-postayla bildir",
            @"Report on GitHub": @"GitHub'da bildir",
            @"Reset": @"Sıfırla",
            @"Reset All PwEevee Settings": @"Tüm PwEevee ayarlarını sıfırla",
            @"Search": @"Ara",
            @"Settings backup": @"Ayar yedeği",
            @"Sidebar badge text": @"Kenar çubuğu rozet metni",
            @"Sign Spotify again soon": @"Spotify'ı yakında yeniden imzalayın",
            @"Signed until": @"İmza geçerlilik tarihi",
            @"Spotify Free": @"Spotify Ücretsiz",
            @"Spotify account & session": @"Spotify hesabı ve oturumu",
            @"Spotify downloads": @"Spotify indirmeleri",
            @"Still to port": @"Uyarlanacaklar",
            @"System": @"Sistem",
            @"English": @"İngilizce",
            @"Tap to view the latest release": @"En son sürümü görmek için dokun",
            @"The language of these pages; System follows the phone": @"Bu sayfaların dili; Sistem telefonu izler",
            @"The lock screen cannot open Spotify": @"Kilit ekranı Spotify'ı açamıyor",
            @"The repository": @"Depo",
            @"Upcoming concerts": @"Yaklaşan konserler",
            @"Version": @"Sürüm",
            @"Vibrations": @"Titreşimler",
            @"Welcome tour": @"Tanıtım turu",
            @"What it holds": @"Neler içerir",
            @"Your audio presets": @"Ses ön ayarlarınız",
        };
    });
    return table;
}

NSString *SGLanguageCode(void) {
    NSInteger chosen = SGInt(SGKeyLanguage, 0);
    if (chosen == 1) return @"en";
    if (chosen == 2) return @"ja";
    if (chosen == 3) return @"tr";
    NSString *preferred = NSLocale.preferredLanguages.firstObject;
    if (preferred.length < 2) return @"en";
    return [preferred substringToIndex:2].lowercaseString;
}

static NSDictionary<NSString *, NSString *> *sgTable(NSString *code) {
    if ([code isEqualToString:@"ja"]) return sgJapanese();
    if ([code isEqualToString:@"tr"]) return sgTurkish();
    return nil;
}

NSString *SGLocalized(NSString *english) {
    if (!english.length) return english;
    NSString *translated = sgTable(SGLanguageCode())[english];
    return translated.length ? translated : english;
}

NSArray<NSString *> *SGLanguageChoices(void) {
    return @[@"System", @"English", @"日本語", @"Türkçe"];
}
