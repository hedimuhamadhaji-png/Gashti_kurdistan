import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'data.dart';
import 'validation.dart';

const _bg = Color(0xFF0B1F17);
const _card = Color(0xFF143527);
const _gold = Color(0xFFF2C23A);
const _cream = Color(0xFFF7F0DC);

Widget _page(String title, Widget body) => Directionality(
  textDirection:
      AppStore.instance.lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
  child: Scaffold(
    backgroundColor: _bg,
    appBar: AppBar(title: Text(title)),
    body: body,
  ),
);

String _t(String ku, String ar, String en) => switch (AppStore.instance.lang) {
  AppLang.ku => ku,
  AppLang.ar => ar,
  AppLang.en => en,
};

/// Seasonal event banner (offline, by date): Newroz, autumn, Yalda.
/// Title follows the selected language (ku/ar/en).
({String emoji, String title})? seasonalEvent(DateTime now) {
  if (now.month == 3) {
    return (
      emoji: '🌸',
      title: _t('نەورۆز پیرۆز بێت!', 'نوروز مبارك!', 'Happy Newroz!'),
    );
  }
  // Yalda is the night of 21 December; show it only around that
  // night so the greeting never lingers after it has passed.
  if (now.month == 12 && now.day >= 20 && now.day <= 22) {
    return (
      emoji: '🌙',
      title: _t(
        'شەوی یەڵدا پیرۆز بێت!',
        'ليلة يلدا مباركة!',
        'Happy Yalda Night!',
      ),
    );
  }
  if (now.month == 9 || now.month == 10) {
    return (
      emoji: '🍂',
      title: _t('پاییزی کوردستان', 'خريف كردستان', 'Autumn in Kurdistan'),
    );
  }
  return null;
}

/// Hints: exchange coins earned in the game for hints.
/// Everything is earned by playing; nothing is sold.
class HintsPage extends StatelessWidget {
  const HintsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.instance;
    return _page(
      _t('ئاماژەکان', 'التلميحات', 'Hints'),
      ListenableBuilder(
        listenable: s,
        builder:
            (context, _) => ListView(
              padding: const EdgeInsets.all(20),
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset(
                    'assets/pictures/hints.webp',
                    height: 160,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -0.35),
                    cacheWidth: 720,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '${_t('دراو', 'عملات', 'Coins')}: ${locNum(s.coins, s.lang)} • '
                  '${_t('ئاماژە', 'تلميحات', 'Hints')}: ${locNum(s.hints, s.lang)}',
                  style: const TextStyle(color: _gold, fontSize: 19),
                ),
                const SizedBox(height: 16),
                for (final (count, cost) in [(1, 30), (5, 120), (10, 200)])
                  Card(
                    color: _card,
                    child: ListTile(
                      leading: const Icon(Icons.lightbulb, color: _gold),
                      title: Text(
                        '${locNum(count, s.lang)} ${_t('ئاماژە', 'تلميح', 'hints')}',
                        style: const TextStyle(color: _cream),
                      ),
                      subtitle: Text(
                        '${locNum(cost, s.lang)} ${_t('دراو', 'عملة', 'coins')}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      trailing: FilledButton(
                        onPressed: () {
                          final ok = s.exchangeCoinsForHints(count, cost);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? _t('کڕدرا ✓', 'تم الشراء ✓', 'Bought ✓')
                                    : _t(
                                      'دراوەکەت بەش ناکات',
                                      'عملاتك لا تكفي',
                                      'Not enough coins',
                                    ),
                              ),
                            ),
                          );
                        },
                        child: Text(_t('بیکڕە', 'اشترِ', 'Buy')),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  _t(
                    'ئاماژە لە پەزڵدا وێنە تەواوەکە نیشان دەدات. دراوەکان تەنها بە یاریکردن دەست دەکەون و بەهای ڕاستەقینەیان نییە.',
                    'التلميح يُظهر الصورة الكاملة في اللغز. العملات تُكتسب باللعب فقط ولا قيمة حقيقية لها.',
                    'A hint reveals the full picture in a puzzle. Coins are earned only by playing and have no real-world value.',
                  ),
                  style: const TextStyle(color: Colors.white54),
                ),
              ],
            ),
      ),
    );
  }
}

/// Zoomable Kurdistan map + searchable place list (242 places with photos).
class MapPage extends StatefulWidget {
  const MapPage({super.key});
  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  String _search = '';

  // GameData.load() returns a cached future, so this FutureBuilder
  // never resubscribes on rebuild.
  @override
  Widget build(BuildContext context) => _page(
    _t('نەخشەی کوردستان', 'خريطة كردستان', 'Kurdistan Map'),
    FutureBuilder<GameData>(
      future: GameData.load(),
      builder: (context, snap) {
        // All 242 places (lazy sliver list below builds only visible
        // rows); search matches Kurdish, Arabic and English names.
        final places =
            (snap.data?.album ?? const <AlbumCard>[])
                .where((c) => c.kind == 'place')
                .where((c) => c.matchesName(_search))
                .toList();
        // Lazy sliver list: only visible place rows are built and
        // their thumbnails decoded.
        return CustomScrollView(
          scrollCacheExtent: ScrollCacheExtent.pixels(600),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: InteractiveViewer(
                        minScale: 1,
                        maxScale: 5,
                        child: Image.asset(
                          'assets/pictures/kurdistan-map-clean.webp',
                          fit: BoxFit.cover,
                          // Kept high: this image is pinch-zoomed.
                          cacheWidth: 1024,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      onChanged:
                          (v) => setState(() => _search = cleanSearchQuery(v)),
                      decoration: InputDecoration(
                        hintText: S(AppStore.instance.lang).searchHint,
                        prefixIcon: const Icon(Icons.search, color: _gold),
                        filled: true,
                        fillColor: _card,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _t(
                        '${locNum(places.length, AppStore.instance.lang)} شوێن',
                        '${locNum(places.length, AppStore.instance.lang)} مكان',
                        '${places.length} places',
                      ),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              sliver: SliverList.builder(
                itemCount: places.length,
                itemBuilder: (context, i) {
                  final c = places[i];
                  return RepaintBoundary(
                    child: Card(
                      color: _card,
                      child: ListTile(
                        leading:
                            c.photoAsset == null
                                ? const Icon(Icons.location_city, color: _gold)
                                : ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.asset(
                                    c.photoAsset!,
                                    width: 52,
                                    height: 52,
                                    fit: BoxFit.cover,
                                    cacheWidth: 156,
                                  ),
                                ),
                        title: Text(
                          c.nameFor(AppStore.instance.lang.code),
                          style: const TextStyle(color: _cream),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Privacy policy (trilingual, offline). Matches the published policy
/// draft: everything is stored on the device only, Android backup is
/// disabled, no tracking, no advertising, no in-app purchases, and
/// account deletion removes every stored key.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext context) => _page(
    _t('سیاسەتی تایبەتمەندی', 'سياسة الخصوصية', 'Privacy Policy'),
    ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          _t(
            'گەشتی کوردستان — دروستکراوە لەلایەن هێدی حاجی.\n\n'
                '• ئەپەکە ئۆفلاین کار دەکات و هەژماری ئۆنلاین هەڵبژاردەیە: بێ هەژمار هیچ داتایەک نانێردرێت. ئەگەر هەژمار دروست بکەیت، ئیمەیڵەکەت و پێشکەوتنەکەت لەسەر سێرڤەرەکە (Supabase) دەپارێزرێن بۆ هاوکاتکردن لە نێوان ئامێرەکانتدا؛ دەتوانیت هەر کاتێک هەژمارە ئۆنلاینەکە بسڕیتەوە.\n'
                '• ئەمانە تەنها لەسەر ئامێرەکەی خۆت دەپارێزرێن: پێشکەوتن (ئاستەکان، باشترین ئەنجامی پرسیار، پێشکەوتنی یاریی وشە)، دراو و ئاماژە، ڕۆژەکانی چوونەژوورەوەی ڕۆژانە، ڕێکخستنەکان (زمان، دەنگ، ئاستی قورسی، مۆسیقا)، کۆد و ئەنجامی ڕکابەری، دەقی هەڵە/پێشنیار کە دەنووسیت، و — تەنها ئەگەر خۆت بینووسیت — ناو و شارەکەت. ئێمە ناتوانین ئەمانە ببینین و نافرۆشرێن و هاوبەش ناکرێن.\n'
                '• ژمارەی تەلەفۆن، شوێن، پەیوەندییەکان، کامێرا، مایکرۆفۆن و ناسنامەی ڕێکلام کۆ ناکرێنەوە. ئیمەیڵ تەنیا بۆ هەژمارە ئۆنلاینە هەڵبژاردەکەیە و وشەی نهێنی بە شێوەی پارێزراو لەلایەن Supabase دەپارێزرێت؛ ئێمە نایبینین. هیچ ڕێکلام، شوێنپێهەڵگرتن (tracking) و شیکارییەک لە ئەپەکەدا نییە.\n'
                '• لەم وەشانەدا کڕینی ناو ئەپ و ڕێکلام نییە. دراو و ئاماژە بە یاریکردن دەست دەکەون، بەهای ڕاستەقینەیان نییە و ناگۆڕدرێن بۆ پارە.\n'
                '• وێنەی تایبەتی خۆت بۆ پەزڵەکە تەنها لە بیرگەدا بەکاردێت؛ پاشەکەوت ناکرێت و بار ناکرێت.\n'
                '• پاشەکەوتی ئۆتۆماتیکیی ئەندرۆید (backup) بۆ ئەم ئەپە کوژاوەتەوە، بۆیە داتاکانت لە ئامێرەکەت دەمێننەوە و بۆ هەژماری گووگڵەکەت ناچن.\n'
                '• دەتوانیت هەر کاتێک لە بەشی هەژمار هەموو داتاکانت بسڕیتەوە — بە ڕێکخستنەکان و کۆدەکانی ڕکابەریشەوە — یان ئەپەکە بسڕیتەوە (uninstall) کە داتاکانی لە ئامێرەکەت دەسڕێتەوە.\n'
                '• ئەگەر قفڵی پەنجەمۆر/ڕووخسار چالاک بکەیت، پشکنینەکە سیستەمی ئامێرەکەت دەیکات؛ ئێمە زانیاری پەنجەمۆر یان ڕووخسارەکەت نابینین و پاشەکەوتی ناکەین، تەنیا وەڵامی بەڵێ/نا وەردەگرین.\n'
                '• مۆڵەتی ئینتەرنێت تەنیا بۆ هاوکاتکردنی هەژمارە ئۆنلاینەکەیە؛ یاری ئۆفلاین ئینتەرنێتی ناوێت. ڕێکلامی تاقیکاری تەنیا لە وەشانی وێبدایە.',
            'گەشتی کوردستان — من صنع هيدي حاجي.\n\n'
                '• يعمل التطبيق دون اتصال، والحساب عبر الإنترنت اختياري: بدون حساب لا تُرسل أي بيانات. إن أنشأت حساباً، يُحفظ بريدك وتقدمك على الخادم (Supabase) للمزامنة بين أجهزتك؛ ويمكنك حذف الحساب عبر الإنترنت في أي وقت.\n'
                '• تُحفظ هذه البيانات على جهازك فقط: التقدم (المستويات، أفضل نتيجة في الأسئلة، تقدم لعبة الكلمات)، العملات والتلميحات، أيام الدخول اليومي، الإعدادات (اللغة، الصوت، الصعوبة، الموسيقى)، رموز ونتائج التحدي، نصوص الملاحظات التي تكتبها، و — فقط إن أدخلتهما — اسمك ومدينتك. لا يمكننا رؤيتها ولا تُباع ولا تُشارك.\n'
                '• لا نجمع رقم الهاتف أو الموقع أو جهات الاتصال أو الكاميرا أو الميكروفون أو معرّفات الإعلانات. البريد الإلكتروني للحساب الاختياري فقط، وكلمة المرور يحفظها Supabase بشكل آمن؛ لا نراها. لا إعلانات ولا تتبع ولا تحليلات في التطبيق.\n'
                '• لا مشتريات داخل التطبيق ولا إعلانات في هذا الإصدار. العملات والتلميحات تُكتسب باللعب، بلا قيمة حقيقية، ولا تُستبدل بمال.\n'
                '• صورتك الخاصة للأحجية تُستخدم في الذاكرة فقط؛ لا تُحفظ ولا تُرفع.\n'
                '• النسخ الاحتياطي التلقائي في أندرويد معطّل لهذا التطبيق، فتبقى بياناتك على جهازك ولا تذهب إلى حسابك في غوغل.\n'
                '• يمكنك حذف كل بياناتك في أي وقت من قسم الحساب — بما فيها الإعدادات ورموز التحدي — أو إلغاء تثبيت التطبيق فيُحذف ما على جهازك.\n'
                '• إذا فعّلت قفل البصمة/الوجه، يقوم نظام جهازك بالفحص؛ لا نرى بيانات بصمتك أو وجهك ولا نحفظها، نتلقى فقط نعم/لا.\n'
                '• إذن الإنترنت لمزامنة الحساب الاختياري فقط؛ اللعب دون اتصال لا يحتاج إنترنت. الإعلانات التجريبية في نسخة الويب فقط.',
            'Kurd Journey — made by Hedi Haji.\n\n'
                '• The app works offline and the online account is optional: without an account, no data is sent anywhere. If you create an account, your email and progress are stored on the server (Supabase) to sync between your devices; you can delete the online account at any time.\n'
                '• Stored on your device only: game progress (levels, quiz best score, word-game progress), coins and hints, daily check-in dates, settings (language, sound, difficulty, music), duel challenge codes/results, any feedback text you write, and — only if you enter them — a display name and city. We cannot see this data, and it is not sold or shared.\n'
                '• We do not collect your phone number, location, contacts, camera or microphone data, or advertising identifiers. Email is only for the optional online account, and your password is stored securely by Supabase; we never see it. There is no advertising, tracking or analytics software in the app.\n'
                '• This version has no in-app purchases and no ads. Coins and hints are earned by playing, have no real-world value, and cannot be exchanged for money.\n'
                '• Your own photo for the custom jigsaw is used only in memory; it is not stored or uploaded.\n'
                '• Android automatic backup is disabled for this app, so your data stays on your device and is not copied to your Google account.\n'
                '• You can delete all your data at any time from the Account section — including settings and duel codes — or uninstall the app, which removes its on-device data.\n'
                '• If you turn on the fingerprint/face lock, your device system does the check; we never see or store fingerprint or face data, we only receive yes/no.\n'
                '• The INTERNET permission is only for optional account sync; offline play needs no internet. Test ads exist only in the web version.',
          ),
          style: const TextStyle(color: _cream, fontSize: 17, height: 1.7),
        ),
      ],
    ),
  );
}

/// Open-source licences: the bundled fonts (SIL OFL 1.1, full text
/// loaded from assets) plus Flutter/package licences.
class OpenSourceLicencesPage extends StatelessWidget {
  const OpenSourceLicencesPage({super.key});

  static const _fonts = <(String, String)>[
    ('Vazirmatn', 'assets/fonts/OFL-Vazirmatn.txt'),
    ('Noto Kufi Arabic', 'assets/fonts/OFL-NotoKufiArabic.txt'),
    ('Noto Sans Arabic', 'assets/fonts/OFL-NotoSansArabic.txt'),
  ];

  @override
  Widget build(BuildContext context) => _page(
    _t('مۆڵەتە کراوەکان', 'التراخيص مفتوحة المصدر', 'Open-Source Licences'),
    ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          _t(
            'فۆنتەکانی ئەم ئەپە بە مۆڵەتی SIL Open Font License 1.1 بڵاوکراونەتەوە:',
            'خطوط هذا التطبيق مرخّصة بموجب SIL Open Font License 1.1:',
            'The fonts in this app are licensed under the SIL Open Font License 1.1:',
          ),
          style: const TextStyle(color: _cream, fontSize: 17, height: 1.6),
        ),
        const SizedBox(height: 12),
        for (final (name, asset) in _fonts)
          Card(
            color: _card,
            child: ExpansionTile(
              iconColor: _gold,
              collapsedIconColor: _gold,
              title: Text(name, style: const TextStyle(color: _cream)),
              subtitle: const Text(
                'SIL Open Font License 1.1',
                style: TextStyle(color: Colors.white54),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: FutureBuilder<String>(
                    future: rootBundle.loadString(asset),
                    builder:
                        (context, snap) => SelectableText(
                          snap.data ?? '…',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Card(
          color: _card,
          child: ListTile(
            leading: const Icon(Icons.code, color: _gold),
            title: Text(
              _t(
                'مۆڵەتی فلاتەر و پاکێجەکان',
                'تراخيص Flutter والحزم',
                'Flutter & package licences',
              ),
              style: const TextStyle(color: _cream),
            ),
            trailing: const Icon(Icons.chevron_right, color: _gold),
            onTap:
                () => showLicensePage(
                  context: context,
                  applicationName: 'Kurd Journey',
                  applicationLegalese: '© Hedi Haji',
                ),
          ),
        ),
      ],
    ),
  );
}

/// Terms of use (trilingual, offline).
class TermsPage extends StatelessWidget {
  const TermsPage({super.key});
  @override
  Widget build(BuildContext context) => _page(
    _t('مەرجەکانی بەکارهێنان', 'شروط الاستخدام', 'Terms of Use'),
    ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          _t(
            '• یارییەکە بۆ خۆشی و فێربوونی کلتوور و مێژووی کوردییە.\n'
                '• دراو و ئاماژەکانی ناو یاری بەهای ڕاستەقینەیان نییە و ناگۆڕدرێن بۆ پارە.\n'
                '• ناوەڕۆکی مێژوویی بۆ زانیاریی گشتییە؛ سەرچاوەکان لە هەر بابەتێکدا نووسراون.\n'
                '• بەکارهێنانی خراپ، فێڵکردن لە پێشەنگەکاندا یان زیانگەیاندن بە یارییەکە ڕێگەپێدراو نییە.\n'
                '• ئەم مەرجانە لەگەڵ وەشانە نوێیەکاندا دەکرێت نوێ بکرێنەوە.',
            '• اللعبة للمتعة وتعلم الثقافة والتاريخ الكردي.\n'
                '• العملات والتلميحات بلا قيمة حقيقية ولا تُستبدل بمال.\n'
                '• المحتوى التاريخي للمعلومات العامة والمصادر مذكورة في كل موضوع.\n'
                '• الغش أو إساءة الاستخدام غير مسموح.',
            '• The game is for fun and learning Kurdish culture and history.\n'
                '• In-game coins and hints have no real-world value and cannot be exchanged for money.\n'
                '• Historical content is for general information; sources are listed in each article.\n'
                '• Cheating or abusing the game is not allowed.\n'
                '• These terms may be updated with new versions.',
          ),
          style: const TextStyle(color: _cream, fontSize: 17, height: 1.7),
        ),
      ],
    ),
  );
}

/// Image credits & licences (attribution for Wikimedia Commons photos,
/// CC BY / CC BY-SA etc.; own illustrations are project work).
/// Data: assets/data/image_credits.json, generated by
/// tools/replace_images_licence_clean.py (23 December 2026).
class ImageCreditsPage extends StatelessWidget {
  const ImageCreditsPage({super.key});

  /// Loaded and parsed once; rebuilds reuse the same future/result
  /// instead of re-decoding the credits JSON every time.
  static Future<List<Map<String, dynamic>>>? _entries;
  static Future<List<Map<String, dynamic>>> _loadEntries() =>
      _entries ??= rootBundle
          .loadString('assets/data/image_credits.json')
          .then(
            (raw) => (jsonDecode(raw) as List).cast<Map<String, dynamic>>(),
          );

  @override
  Widget build(BuildContext context) => _page(
    _t('سەرچاوەی وێنەکان', 'مصادر الصور', 'Image Credits'),
    FutureBuilder<List<Map<String, dynamic>>>(
      future: _loadEntries(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator(color: _gold));
        }
        final entries = snap.data!;
        return ListView.builder(
          scrollCacheExtent: ScrollCacheExtent.pixels(600),
          padding: const EdgeInsets.all(16),
          itemCount: entries.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _t(
                    'وێنەکان یان لە Wikimedia Commons بە مۆڵەتی ئازاد وەرگیراون (ناوی وێنەگر و مۆڵەتەکە لە خوارەوە نووسراوە) یان وێنەی ڕەسەنی ئەم پڕۆژەیەن. وێنەکان بۆ ئەپەکە بچووک/بڕاون.',
                    'الصور إما من Wikimedia Commons برخص حرة (المصور والرخصة مذكوران أدناه) أو رسوم أصلية لهذا المشروع. تم تصغير/قص الصور للتطبيق.',
                    'Photos are either freely licensed from Wikimedia Commons (photographer and licence below) or original illustrations made for this project. Images were cropped/resized for the app.',
                  ),
                  style: const TextStyle(color: _cream, height: 1.6),
                ),
              );
            }
            final e = entries[i - 1];
            return Card(
              color: _card,
              child: ListTile(
                title: Text(
                  '${e['file']}',
                  style: const TextStyle(color: _cream, fontSize: 13),
                ),
                subtitle: Text(
                  '${e['author']}\n${e['licence']}'
                  '${e['licence_url'] != null ? '\n${e['licence_url']}' : ''}'
                  '\n${e['source']}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

/// Feedback / report a bug. Saved on device for now (honest label);
/// sent to the owner once the online backend is connected.
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});
  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _controller = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final s = AppStore.instance;
    return _page(
      _t('هەڵە ڕاپۆرت بکە', 'الإبلاغ عن خطأ', 'Report a Bug'),
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _controller,
            maxLines: 5,
            maxLength: kMaxFeedbackLength,
            decoration: InputDecoration(
              hintText: _t(
                'هەڵەکە یان پێشنیارەکەت بنووسە…',
                'اكتب الخطأ أو الاقتراح…',
                'Write the bug or suggestion…',
              ),
              filled: true,
              fillColor: _card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              if (_controller.text.trim().isEmpty) return;
              s.addFeedback(_controller.text);
              _controller.clear();
              setState(() {});
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    _t(
                      'سوپاس! لە ئامێرەکەت پاشەکەوت کرا ✓',
                      'شكراً! حُفظ على جهازك ✓',
                      'Thanks! Saved on your device ✓',
                    ),
                  ),
                ),
              );
            },
            child: Text(_t('بنێرە', 'إرسال', 'Send')),
          ),
          const SizedBox(height: 16),
          for (final f in s.feedback.reversed)
            Card(
              color: _card,
              child: ListTile(
                leading: const Icon(Icons.bug_report, color: _gold),
                title: Text(f, style: const TextStyle(color: _cream)),
              ),
            ),
        ],
      ),
    );
  }
}
