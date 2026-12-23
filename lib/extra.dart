import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'data.dart';

const _bg = Color(0xFF0B1F17);
const _card = Color(0xFF143527);
const _gold = Color(0xFFF2C23A);
const _cream = Color(0xFFF7F0DC);

Widget _page(String title, Widget body) => Directionality(
  textDirection: AppStore.instance.lang.isRtl
      ? TextDirection.rtl
      : TextDirection.ltr,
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
({String emoji, String title})? seasonalEvent(DateTime now) {
  if (now.month == 3) return (emoji: '🌸', title: 'نەورۆز پیرۆز بێت!');
  if (now.month == 12) return (emoji: '🌙', title: 'شەوی یەڵدا پیرۆز بێت!');
  if (now.month == 9 || now.month == 10) {
    return (emoji: '🍂', title: 'پاییزی کوردستان');
  }
  return null;
}

/// Hint shop: buy hints with coins earned in game (no real money here;
/// real in-app purchases come with the store build).
class HintShopPage extends StatelessWidget {
  const HintShopPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.instance;
    return _page(
      _t('فرۆشگای ئاماژە', 'متجر التلميحات', 'Hint Shop'),
      ListenableBuilder(
        listenable: s,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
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
                      final ok = s.buyHints(count, cost);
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
                    child: Text(_t('بکڕە', 'اشترِ', 'Buy')),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              _t(
                'ئاماژە لە پەزڵدا وێنە تەواوەکە نیشان دەدات. کڕینی ڕاستەقینە بە پارە لەگەڵ بڵاوکردنەوەی فرۆشگا دێت.',
                'التلميح يُظهر الصورة الكاملة في اللغز. الشراء الحقيقي يأتي مع إصدار المتجر.',
                'A hint reveals the full picture in a puzzle. Real-money purchases come with the store release.',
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
  @override
  Widget build(BuildContext context) => _page(
    _t('نەخشەی کوردستان', 'خريطة كردستان', 'Kurdistan Map'),
    FutureBuilder<GameData>(
      future: GameData.load(),
      builder: (context, snap) {
        final places = (snap.data?.album ?? const <AlbumCard>[])
            .where((c) => c.kind == 'place')
            .where((c) => _search.isEmpty || c.name.contains(_search))
            .toList();
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Image.asset(
                  'assets/pictures/kurdistan-map-clean.webp',
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              onChanged: (v) => setState(() => _search = v.trim()),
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
            const SizedBox(height: 12),
            for (final c in places.take(60))
              Card(
                color: _card,
                child: ListTile(
                  leading: c.photoAsset == null
                      ? const Icon(Icons.location_city, color: _gold)
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset(
                            c.photoAsset!,
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                          ),
                        ),
                  title: Text(c.name, style: const TextStyle(color: _cream)),
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// Privacy policy (trilingual, offline). Honest for current build:
/// everything is stored on the device; no tracking, no ads yet.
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
                '• پێشکەوتن، دراو، ناو و شارەکەت تەنها لەسەر ئامێرەکەی خۆت دەپارێزرێن.\n'
                '• هیچ شوێنپێهەڵگرتنێک (tracking) نییە و هیچ داتایەک نافرۆشرێت.\n'
                '• لەم وەشانەدا ڕێکلام و کڕینی ناو ئەپ نییە؛ ئەگەر لە داهاتوودا زیاد کران، ئەم سیاسەتە نوێ دەکرێتەوە و پێشتر ئاگادارت دەکەینەوە.\n'
                '• دەتوانیت هەر کاتێک لە بەشی هەژمار هەموو داتاکانت بسڕیتەوە.\n'
                '• وێنەی تایبەتی خۆت (ئەگەر بەکار بهێنرێت) لەسەر ئامێرەکەت دەمێنێتەوە و بار ناکرێت.',
            'گەشتی کوردستان — من صنع هيدي حاجي.\n\n'
                '• تقدمك وعملاتك واسمك ومدينتك تُحفظ على جهازك فقط.\n'
                '• لا تتبع ولا بيع لأي بيانات.\n'
                '• لا إعلانات ولا مشتريات داخل التطبيق في هذا الإصدار؛ إن أُضيفت لاحقاً ستُحدّث هذه السياسة.\n'
                '• يمكنك حذف كل بياناتك في أي وقت من قسم الحساب.',
            'Kurd Journey — made by Hedi Haji.\n\n'
                '• Your progress, coins, name and city are stored only on your device.\n'
                '• No tracking, and no data is sold.\n'
                '• This version has no ads and no in-app purchases; if they are added later, this policy will be updated first.\n'
                '• You can delete all your data at any time from the Account section.\n'
                '• Your own photos, if used, stay on your device and are never uploaded.',
          ),
          style: const TextStyle(color: _cream, fontSize: 17, height: 1.7),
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
            '• یارییەکە بۆ خۆشی و فێربوونی کەلتوور و مێژووی کوردییە.\n'
                '• دراو و ئاماژەەکانی ناو یاری بەهای ڕاستەقینەیان نییە و ناگۆڕدرێن بۆ پارە.\n'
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
