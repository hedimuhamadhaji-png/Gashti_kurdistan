import 'dart:math';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'data.dart';
import 'stage_bar.dart';

const _card = Color(0xFF143527);
const _gold = Color(0xFFF2C23A);

String _t(String ku, String ar, String en) => switch (AppStore.instance.lang) {
  AppLang.ku => ku,
  AppLang.ar => ar,
  AppLang.en => en,
};

/// One jigsaw piece's four edges: 1 = tab out, -1 = blank in, 0 = flat.
class PieceEdges {
  const PieceEdges(this.top, this.right, this.bottom, this.left);
  final int top, right, bottom, left;
}

/// Generate interlocking edges: neighbours always complement each other,
/// border edges are flat.
List<PieceEdges> generateEdges(int cols, int rows, [Random? rng]) {
  final r = rng ?? Random();
  int sign() => r.nextBool() ? 1 : -1;
  // vertical shared edges between (row,col) and (row,col+1)
  final v = List.generate(rows, (_) => List.generate(cols - 1, (_) => sign()));
  final h = List.generate(rows - 1, (_) => List.generate(cols, (_) => sign()));
  return [
    for (var row = 0; row < rows; row++)
      for (var col = 0; col < cols; col++)
        PieceEdges(
          row == 0 ? 0 : -h[row - 1][col],
          col == cols - 1 ? 0 : v[row][col],
          row == rows - 1 ? 0 : h[row][col],
          col == 0 ? 0 : -v[row][col - 1],
        ),
  ];
}

/// Clip path for one piece inside a box of [size]; [tab] is the tab depth
/// reserved on every side, so the piece body is inset by [tab].
Path jigsawPath(Size size, double tab, PieceEdges e) {
  final x0 = tab, y0 = tab, x1 = size.width - tab, y1 = size.height - tab;
  final path = Path()..moveTo(x0, y0);
  void edge(Offset a, Offset b, Offset normal, int type) {
    if (type == 0) {
      path.lineTo(b.dx, b.dy);
      return;
    }
    Offset at(double f, double out) => Offset(
      a.dx + (b.dx - a.dx) * f + normal.dx * out * type,
      a.dy + (b.dy - a.dy) * f + normal.dy * out * type,
    );
    final p35 = at(0.35, 0), p65 = at(0.65, 0);
    path.lineTo(p35.dx, p35.dy);
    // knob: out, round the top, back in
    final c1 = at(0.38, tab * 0.15), c2 = at(0.40, tab * 0.95);
    final top = at(0.50, tab);
    final c3 = at(0.60, tab * 0.95), c4 = at(0.62, tab * 0.15);
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, top.dx, top.dy);
    path.cubicTo(c3.dx, c3.dy, c4.dx, c4.dy, p65.dx, p65.dy);
    path.lineTo(b.dx, b.dy);
  }

  edge(Offset(x0, y0), Offset(x1, y0), const Offset(0, -1), e.top);
  edge(Offset(x1, y0), Offset(x1, y1), const Offset(1, 0), e.right);
  edge(Offset(x1, y1), Offset(x0, y1), const Offset(0, 1), e.bottom);
  edge(Offset(x0, y1), Offset(x0, y0), const Offset(-1, 0), e.left);
  path.close();
  return path;
}

class _PieceClipper extends CustomClipper<Path> {
  _PieceClipper(this.tab, this.edges);
  final double tab;
  final PieceEdges edges;
  @override
  Path getClip(Size size) => jigsawPath(size, tab, edges);
  @override
  bool shouldReclip(_PieceClipper old) => old.edges != edges || old.tab != tab;
}

/// A single shaped piece showing its slice of [image].
class JigsawPiece extends StatelessWidget {
  const JigsawPiece({
    super.key,
    required this.image,
    required this.index,
    required this.cols,
    required this.rows,
    required this.edges,
    required this.cellW,
    required this.cellH,
  });
  final ImageProvider image;
  final int index, cols, rows;
  final PieceEdges edges;
  final double cellW, cellH;

  @override
  Widget build(BuildContext context) {
    final tab = min(cellW, cellH) * 0.22;
    final col = index % cols, row = index ~/ cols;
    return SizedBox(
      width: cellW + tab * 2,
      height: cellH + tab * 2,
      child: ClipPath(
        clipper: _PieceClipper(tab, edges),
        child: Stack(
          children: [
            Positioned(
              left: tab - col * cellW,
              top: tab - row * cellH,
              width: cols * cellW,
              height: rows * cellH,
              child: Image(image: image, fit: BoxFit.cover),
            ),
          ],
        ),
      ),
    );
  }
}

/// One selectable jigsaw picture (level picture or album place photo).
/// [name] is Kurdish; [nameAr]/[nameEn] are used where the source
/// data has them (album cards without ar/en keep the Kurdish name —
/// no fabricated translations).
class JigsawPicture {
  const JigsawPicture(
    this.asset,
    this.name,
    this.category, {
    this.nameAr,
    this.nameEn,
  });
  final String asset;
  final String name;
  final String? nameAr;
  final String? nameEn;
  final String category; // culture | places

  String nameFor(String code) => switch (code) {
    'ar' => nameAr ?? name,
    'en' => nameEn ?? name,
    _ => name,
  };
}

/// All Kurdish cultural pictures available in the app: the 24 level
/// pictures (citadel, flag/map, Newroz, daf, kilim, tea, traditional
/// games, landmarks…) plus all 242 album city/district/subdistrict
/// photos = 266 pictures. Licences are documented per image in
/// assets/data/image_credits.json (Wikimedia CC/PD or own work),
/// shown in-app under Image Sources; audit: tools/audit_licences.py.
List<JigsawPicture> allJigsawPictures(GameData data) => [
  for (final pic in data.pictures)
    JigsawPicture(
      pic.asset,
      ku(pic.name),
      'culture',
      nameAr: pic.name['ar'] as String?,
      nameEn: pic.name['en'] as String?,
    ),
  const JigsawPicture(
    'assets/pictures/kurdistan-map-clean.webp',
    'نەخشەی کوردستان',
    'culture',
    nameAr: 'خريطة كردستان',
    nameEn: 'Map of Kurdistan',
  ),
  const JigsawPicture(
    'assets/pictures/games-traditional.webp',
    'یارییە کلتوورییەکان',
    'culture',
    nameAr: 'الألعاب التقليدية',
    nameEn: 'Traditional Games',
  ),
  const JigsawPicture(
    'assets/pictures/flag.webp',
    'ئاڵای کوردستان',
    'culture',
    nameAr: 'علم كردستان',
    nameEn: 'Flag of Kurdistan',
  ),
  for (final c in data.album)
    if (c.photoAsset != null)
      JigsawPicture(
        c.photoAsset!,
        c.name,
        'places',
        nameAr: c.nameAr,
        nameEn: c.nameEn,
      ),
];

/// Missing cultural categories: placeholder artwork until licensed
/// photos are added (clothes, dengbej, halparke, food, crafts).
const culturePlaceholders = <JigsawPicture>[
  JigsawPicture(
    'assets/culture/clothes.png',
    'جلوبەرگی کوردی (بەم زووانە)',
    'culture',
    nameAr: 'الملابس الكردية (قريباً)',
    nameEn: 'Kurdish Clothes (coming soon)',
  ),
  JigsawPicture(
    'assets/culture/dengbej.png',
    'دەنگبێژ (بەم زووانە)',
    'culture',
    nameAr: 'المغني الشعبي (قريباً)',
    nameEn: 'Dengbej (coming soon)',
  ),
  JigsawPicture(
    'assets/culture/halparke.png',
    'هەڵپەڕکێ (بەم زووانە)',
    'culture',
    nameAr: 'رقصة هلبركي (قريباً)',
    nameEn: 'Halparke (coming soon)',
  ),
  JigsawPicture(
    'assets/culture/food.png',
    'خواردنی کوردی (بەم زووانە)',
    'culture',
    nameAr: 'الطعام الكردي (قريباً)',
    nameEn: 'Kurdish Food (coming soon)',
  ),
  JigsawPicture(
    'assets/culture/crafts.png',
    'دەستڕەنگینی (بەم زووانە)',
    'culture',
    nameAr: 'الحرف اليدوية (قريباً)',
    nameEn: 'Handicrafts (coming soon)',
  ),
];

/// True jigsaw mode: drag interlocking pieces from the tray onto the
/// ghost board; a piece snaps only into its correct slot.
class JigsawPage extends StatefulWidget {
  const JigsawPage({super.key});
  @override
  State<JigsawPage> createState() => _JigsawPageState();
}

class _JigsawPageState extends State<JigsawPage> {
  // Pieces follow the player's saved jigsaw difficulty:
  // easy 12, medium 24, hard 48 (same as the 3 stages).
  int _pieces = switch (AppStore.instance.difficultyFor('jigsaw')) {
    'medium' => 24,
    'hard' => 48,
    _ => 12,
  };
  String _category = 'all'; // all | culture | places
  int _picture = 0;
  late List<PieceEdges> _edges;
  late List<int> _tray;
  final Set<int> _placed = {};
  int? _selected;
  bool _rewarded = false;
  bool _peek = false;
  Uint8List? _customBytes; // user's own photo, stays on device
  late final Future<GameData> _dataFuture = GameData.load();
  GameData? _picturesFor;
  List<JigsawPicture>? _allPictures;
  String? _filteredCategory;
  List<JigsawPicture>? _filteredPictures;

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _customBytes = bytes;
      _reset();
    });
  }

  (int, int) get _grid => switch (_pieces) {
    24 => (6, 4),
    48 => (8, 6),
    _ => (4, 3),
  };
  int get _reward => switch (_pieces) {
    24 => 50,
    48 => 80,
    _ => 30,
  };
  bool get _done => _placed.length == _pieces;

  /// Rebuild the board. Category/stage/difficulty changes pass
  /// [clearCustomPhoto] so the board shows the bundled picture the
  /// UI names, not the player's earlier custom photo; picking a
  /// photo and Start again keep the custom photo.
  void _reset({bool clearCustomPhoto = false}) {
    if (clearCustomPhoto) _customBytes = null;
    final (cols, rows) = _grid;
    _edges = generateEdges(cols, rows);
    _tray = List.generate(_pieces, (i) => i)..shuffle();
    _placed.clear();
    _selected = null;
    _rewarded = false;
    _peek = false;
  }

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _place(int index) {
    setState(() {
      _placed.add(index);
      _tray.remove(index);
      _selected = null;
    });
    if (_done && !_rewarded) {
      _rewarded = true;
      AppStore.instance.addCoins(_reward);
      AppStore.instance.completeStage(
        'jigsaw',
        _pieces == 12 ? 0 : (_pieces == 24 ? 1 : 2),
        3,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = AppStore.instance.lang;
    final (cols, rows) = _grid;
    return Directionality(
      textDirection: lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('پەزڵی پارچەکان', 'أحجية الصور', 'Jigsaw Puzzle')),
        ),
        body: FutureBuilder<GameData>(
          future: _dataFuture,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: _gold),
              );
            }
            // Memoised: rebuilding (select/drag/peek) must not rebuild
            // the 266-picture list or re-filter it every frame.
            if (!identical(_picturesFor, snap.data)) {
              _picturesFor = snap.data;
              _allPictures = [
                ...allJigsawPictures(snap.data!),
                ...culturePlaceholders,
              ];
              _filteredCategory = null;
            }
            final all = _allPictures!;
            if (_filteredCategory != _category) {
              _filteredCategory = _category;
              _filteredPictures =
                  _category == 'all'
                      ? all
                      : all.where((p) => p.category == _category).toList();
            }
            final pictures = _filteredPictures!;
            final pic = pictures[_picture % pictures.length];
            // Cap decode width: bundled assets are <=800px, but a
            // user's own photo can be several thousand px and every
            // piece/peek paints from this one shared bitmap.
            final ImageProvider image = ResizeImage(
              _customBytes != null
                  ? MemoryImage(_customBytes!)
                  : AssetImage(pic.asset),
              width: 1200,
            );
            return ListView(
              scrollCacheExtent: ScrollCacheExtent.pixels(400),
              padding: const EdgeInsets.all(16),
              children: [
                StageBar(
                  total: 3,
                  current: _pieces == 12 ? 0 : (_pieces == 24 ? 1 : 2),
                  unlocked: 2,
                  done: AppStore.instance.doneStage('jigsaw'),
                  labels: [
                    '${_t('ئاست', 'المستوى', 'Level')} ${locNum(1, lang)} • ${locNum(12, lang)} ${_t('پارچە', 'قطعة', 'pieces')}',
                    '${_t('ئاست', 'المستوى', 'Level')} ${locNum(2, lang)} • ${locNum(24, lang)} ${_t('پارچە', 'قطعة', 'pieces')}',
                    '${_t('ئاست', 'المستوى', 'Level')} ${locNum(3, lang)} • ${locNum(48, lang)} ${_t('پارچە', 'قطعة', 'pieces')}',
                  ],
                  onTap:
                      (i) => setState(() {
                        _pieces = [12, 24, 48][i];
                        AppStore.instance.setGameDifficulty(
                          'jigsaw',
                          AppStore.difficultyValues[i],
                        );
                        _reset(clearCustomPhoto: true);
                      }),
                ),
                const SizedBox(height: 10),
                DifficultyBar(
                  game: 'jigsaw',
                  description: _t(
                    'ئاسان: ${locNum(12, lang)} پارچە و وێنەکە بە کاڵی دیارە • مامناوەند: ${locNum(24, lang)} پارچە • سەخت: ${locNum(48, lang)} پارچە، بێ سەیرکردن',
                    'سهل: ${locNum(12, lang)} قطعة والصورة ظاهرة بخفوت • متوسط: ${locNum(24, lang)} قطعة • صعب: ${locNum(48, lang)} قطعة بلا نظرة',
                    'Easy: 12 pieces with a faint picture guide • Medium: 24 pieces • Hard: 48 pieces, no peek',
                  ),
                  onChanged:
                      (v) => setState(() {
                        _pieces = switch (v) {
                          'medium' => 24,
                          'hard' => 48,
                          _ => 12,
                        };
                        _reset(clearCustomPhoto: true);
                      }),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'all',
                      label: Text(
                        '${_t('هەموو', 'الكل', 'All')} (${locNum(all.length, lang)})',
                      ),
                    ),
                    ButtonSegment(
                      value: 'culture',
                      label: Text(_t('کەلتوور', 'ثقافة', 'Culture')),
                    ),
                    ButtonSegment(
                      value: 'places',
                      label: Text(_t('شارەکان', 'المدن', 'Cities')),
                    ),
                  ],
                  selected: {_category},
                  onSelectionChanged:
                      (v) => setState(() {
                        _category = v.first;
                        _picture = 0;
                        _reset(clearCustomPhoto: true);
                      }),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 64,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    scrollCacheExtent: ScrollCacheExtent.pixels(400),
                    itemCount: pictures.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder:
                        (context, i) => RepaintBoundary(
                          child: InkWell(
                            onTap:
                                () => setState(() {
                                  _picture = i;
                                  _reset(clearCustomPhoto: true);
                                }),
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color:
                                      i == _picture % pictures.length
                                          ? _gold
                                          : Colors.white24,
                                  width:
                                      i == _picture % pictures.length ? 3 : 1,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.asset(
                                  pictures[i].asset,
                                  width: 84,
                                  height: 64,
                                  fit: BoxFit.cover,
                                  cacheWidth: 252,
                                ),
                              ),
                            ),
                          ),
                        ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${pic.nameFor(lang.code)} • ${locNum(_placed.length, lang)}/${locNum(_pieces, lang)}',
                        style: const TextStyle(color: _gold, fontSize: 17),
                      ),
                    ),
                    IconButton(
                      tooltip: _t(
                        'پەزڵی وێنەی خۆت',
                        'أحجية صورتك',
                        'Your photo puzzle',
                      ),
                      icon: const Icon(Icons.add_a_photo, color: _gold),
                      onPressed: _pickPhoto,
                    ),
                    IconButton(
                      tooltip: _t('سەیرکردن', 'إلقاء نظرة', 'Peek'),
                      icon: Icon(
                        _peek ? Icons.visibility_off : Icons.visibility,
                        color: _gold,
                      ),
                      onPressed:
                          AppStore.instance.difficultyFor('jigsaw') == 'hard' &&
                                  !_peek
                              ? null
                              : () => setState(() => _peek = !_peek),
                    ),
                    IconButton(
                      tooltip: _t('وێنەیەکی تر', 'صورة أخرى', 'Random picture'),
                      icon: const Icon(Icons.shuffle, color: _gold),
                      onPressed:
                          () => setState(() {
                            _picture = Random().nextInt(pictures.length);
                            _reset(clearCustomPhoto: true);
                          }),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final boardW = constraints.maxWidth;
                    final cellW = boardW / cols;
                    final cellH = cellW * 0.78;
                    final boardH = cellH * rows;
                    final tab = min(cellW, cellH) * 0.22;
                    return SizedBox(
                      height: boardH,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child:
                                  _peek || _done
                                      ? Image(image: image, fit: BoxFit.cover)
                                      : AppStore.instance.difficultyFor(
                                            'jigsaw',
                                          ) ==
                                          'easy'
                                      ? Opacity(
                                        opacity: 0.35,
                                        child: Image(
                                          image: image,
                                          fit: BoxFit.cover,
                                        ),
                                      )
                                      : Container(
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF08150F),
                                          border: Border.all(
                                            color: _gold,
                                            width: 2,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                            ),
                          ),
                          for (var i = 0; i < _pieces; i++)
                            Positioned(
                              left: (i % cols) * cellW,
                              top: (i ~/ cols) * cellH,
                              width: cellW,
                              height: cellH,
                              child: DragTarget<int>(
                                onWillAcceptWithDetails: (d) => d.data == i,
                                onAcceptWithDetails: (d) => _place(d.data),
                                builder:
                                    (context, cand, _) => InkWell(
                                      onTap:
                                          _selected == i
                                              ? () => _place(i)
                                              : null,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color:
                                                cand.isNotEmpty
                                                    ? _gold
                                                    : Colors.white24,
                                            width: cand.isNotEmpty ? 2.5 : 1,
                                          ),
                                        ),
                                      ),
                                    ),
                              ),
                            ),
                          for (final i in _placed)
                            Positioned(
                              left: (i % cols) * cellW - tab,
                              top: (i ~/ cols) * cellH - tab,
                              child: JigsawPiece(
                                image: image,
                                index: i,
                                cols: cols,
                                rows: rows,
                                edges: _edges[i],
                                cellW: cellW,
                                cellH: cellH,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                if (_done) ...[
                  Text(
                    '🎉 ${_t('پیرۆزە! پەزڵەکەت تەواو کرد', 'أحسنت! أكملت الأحجية', 'Well done! Puzzle complete')} +${locNum(_reward, lang)} ${_t('دراو', 'عملة', 'coins')} 🪙',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _gold,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                ] else
                  Text(
                    _t(
                      'پارچەکان ڕابکێشە بۆ شوێنی ڕاستیان، یان پارچەیەک هەڵبژێرە و شوێنەکەی دابگرە.',
                      'اسحب القطع إلى مكانها الصحيح، أو اختر قطعة ثم اضغط مكانها.',
                      'Drag pieces to their correct slot, or tap a piece then its slot.',
                    ),
                    style: const TextStyle(color: Colors.white70),
                  ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.15,
                    children: [
                      for (final i in _tray)
                        RepaintBoundary(
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: Draggable<int>(
                              data: i,
                              feedback: Material(
                                color: Colors.transparent,
                                child: JigsawPiece(
                                  image: image,
                                  index: i,
                                  cols: cols,
                                  rows: rows,
                                  edges: _edges[i],
                                  cellW: 74,
                                  cellH: 58,
                                ),
                              ),
                              childWhenDragging: Opacity(
                                opacity: 0.3,
                                child: JigsawPiece(
                                  image: image,
                                  index: i,
                                  cols: cols,
                                  rows: rows,
                                  edges: _edges[i],
                                  cellW: 74,
                                  cellH: 58,
                                ),
                              ),
                              child: InkWell(
                                onTap:
                                    () => setState(
                                      () =>
                                          _selected = _selected == i ? null : i,
                                    ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color:
                                          _selected == i
                                              ? _gold
                                              : Colors.transparent,
                                      width: 2.5,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: JigsawPiece(
                                    image: image,
                                    index: i,
                                    cols: cols,
                                    rows: rows,
                                    edges: _edges[i],
                                    cellW: 74,
                                    cellH: 58,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => setState(_reset),
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    _t('دووبارە دەستپێبکە', 'ابدأ من جديد', 'Start again'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
