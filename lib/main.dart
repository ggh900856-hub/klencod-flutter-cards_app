import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const CardsApp());

class CardsApp extends StatelessWidget {
  const CardsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'بطاقات وشهادات',
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1B5E8C),
      ),
      home: const HomeScreen(),
    );
  }
}

// ---------------------------------------------------------------------------
// أدوات مشتركة
// ---------------------------------------------------------------------------
const List<Color> kSwatches = [
  Color(0xFF1B5E8C),
  Color(0xFF2E7D32),
  Color(0xFF6A1B9A),
  Color(0xFFB71C1C),
  Color(0xFFB8860B),
  Color(0xFF00695C),
  Color(0xFF37474F),
  Color(0xFFE65100),
];

const String kStampPrefKey = 'stamp_v1';

int _idCounter = 0;

/// خانة واحدة: اسم الخانة + قيمتها
class FieldItem {
  final int id = _idCounter++;
  final TextEditingController label;
  final TextEditingController value;

  FieldItem({String label = '', String value = ''})
      : label = TextEditingController(text: label),
        value = TextEditingController(text: value);

  Map<String, dynamic> toJson() => {'l': label.text, 'v': value.text};

  static FieldItem fromJson(Map<String, dynamic> j) => FieldItem(
      label: (j['l'] ?? '') as String, value: (j['v'] ?? '') as String);
}

Future<Map<String, dynamic>?> loadConfig(String key) async {
  final p = await SharedPreferences.getInstance();
  final s = p.getString(key);
  if (s == null) return null;
  try {
    return jsonDecode(s) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

Future<void> saveConfig(String key, Map<String, dynamic> data) async {
  final p = await SharedPreferences.getInstance();
  await p.setString(key, jsonEncode(data));
}

Future<void> clearConfig(String key) async {
  final p = await SharedPreferences.getInstance();
  await p.remove(key);
}

/// يفتح المعرض ويرجّع مسار الصورة المختارة (أو null)
Future<String?> pickImagePath() async {
  final x = await ImagePicker()
      .pickImage(source: ImageSource.gallery, imageQuality: 92);
  return x?.path;
}

/// يرجّع المسار لو الملف لسه موجود
String? existingPath(dynamic p) {
  if (p is String && p.isNotEmpty && File(p).existsSync()) return p;
  return null;
}

/// تصميم الختم المحفوظ (من قسم الختم)
class StampStyle {
  final String top;
  final String main;
  final String bottom;
  final int shape;
  final Color color;
  final double border;
  final double size;
  final double rotation;
  final double opacity;
  final bool tile;

  const StampStyle({
    this.top = 'معتمد',
    this.main = 'ختم',
    this.bottom = '',
    this.shape = 0,
    this.color = const Color(0xFFB71C1C),
    this.border = 4,
    this.size = 0.35,
    this.rotation = -0.2,
    this.opacity = 0.85,
    this.tile = false,
  });

  factory StampStyle.fromJson(Map<String, dynamic> j) => StampStyle(
        top: (j['top'] ?? 'معتمد') as String,
        main: (j['main'] ?? 'ختم') as String,
        bottom: (j['bottom'] ?? '') as String,
        shape: (j['shape'] ?? 0) as int,
        color: Color((j['color'] as int?) ?? 0xFFB71C1C),
        border: ((j['border'] ?? 4) as num).toDouble(),
        size: ((j['size'] ?? 0.35) as num).toDouble(),
        rotation: ((j['rotation'] ?? -0.2) as num).toDouble(),
        opacity: ((j['opacity'] ?? 0.85) as num).toDouble(),
        tile: (j['tile'] ?? false) as bool,
      );
}

Future<StampStyle> loadStampStyle() async {
  final j = await loadConfig(kStampPrefKey);
  if (j == null) return const StampStyle();
  try {
    return StampStyle.fromJson(j);
  } catch (_) {
    return const StampStyle();
  }
}

Future<bool> confirmDialog(BuildContext context, String text) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء')),
        TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد')),
      ],
    ),
  );
  return r ?? false;
}

Future<void> saveBoundaryToGallery(
    BuildContext context, GlobalKey key, String prefix) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final ctx = key.currentContext;
    if (ctx == null) {
      messenger.showSnackBar(const SnackBar(
          content: Text('التصميم مش ظاهر حاليًا، اطلع لفوق وجرّب تاني')));
      return;
    }
    final boundary = ctx.findRenderObject() as RenderRepaintBoundary;
    final ratio = 1800 / boundary.size.width;
    final ui.Image image = await boundary.toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = data!.buffer.asUint8List();
    await Gal.putImageBytes(bytes,
        name: '${prefix}_${DateTime.now().millisecondsSinceEpoch}');
    messenger.showSnackBar(
        const SnackBar(content: Text('تم الحفظ في المعرض ✅')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e')));
  }
}

Widget buildField(TextEditingController c, String label,
    {TextInputType? type, int maxLines = 1, ValueChanged<String>? onChanged}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      keyboardType: type,
      maxLines: maxLines,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

Widget sectionTitle(String t) {
  return Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 10),
    child: Text(t,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
  );
}

/// اختيار لون من مجموعة ألوان
class ColorRow extends StatelessWidget {
  final String title;
  final Color selected;
  final ValueChanged<Color> onPick;

  const ColorRow(
      {super.key,
      required this.title,
      required this.selected,
      required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final c in kSwatches)
                GestureDetector(
                  onTap: () => onPick(c),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c.toARGB32() == selected.toARGB32()
                            ? Colors.black
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: c.toARGB32() == selected.toARGB32()
                        ? const Icon(Icons.check, color: Colors.white, size: 20)
                        : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// أزرار التحكم في الخلفية (اختيار / إزالة / وضوح)
class BgControls extends StatelessWidget {
  final String? path;
  final double opacity;
  final VoidCallback onPick;
  final VoidCallback onRemove;
  final ValueChanged<double> onOpacity;
  final VoidCallback onOpacityEnd;

  const BgControls({
    super.key,
    required this.path,
    required this.opacity,
    required this.onPick,
    required this.onRemove,
    required this.onOpacity,
    required this.onOpacityEnd,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.wallpaper),
                label: Text(path == null ? 'اختيار خلفية' : 'تغيير الخلفية'),
              ),
            ),
            if (path != null) ...[
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: onRemove,
                icon: const Icon(Icons.close),
                label: const Text('إزالة'),
              ),
            ],
          ],
        ),
        if (path != null) ...[
          const SizedBox(height: 10),
          const Text('وضوح الخلفية',
              style: TextStyle(fontWeight: FontWeight.w600)),
          Slider(
            value: opacity.clamp(0.1, 1.0).toDouble(),
            min: 0.1,
            max: 1.0,
            onChanged: onOpacity,
            onChangeEnd: (_) => onOpacityEnd(),
          ),
        ],
      ],
    );
  }
}

/// أزرار الختم داخل البطاقة / الشهادة
class StampControls extends StatelessWidget {
  final bool on;
  final bool tile;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final VoidCallback onReset;

  const StampControls({
    super.key,
    required this.on,
    required this.tile,
    required this.onAdd,
    required this.onRemove,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!on) ...[
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.verified),
            label: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('إضافة الختم', style: TextStyle(fontSize: 16)),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'بيضيف الختم اللي صممته في قسم "ختم / علامة مائية".',
            style: TextStyle(color: Colors.black54),
          ),
        ] else ...[
          Text(
            tile
                ? 'الختم متكرر كعلامة مائية على التصميم كله.'
                : 'اسحب الختم لتحريكه، وبإصبعين كبّره وادوّره.',
            style: const TextStyle(color: Colors.black54),
          ),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: onRemove,
                  icon: const Icon(Icons.close),
                  label: const Text('إزالة الختم'),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: onReset,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('إرجاع مكانه وحجمه'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// محرر الخانات: إضافة / حذف / تغيير الاسم والقيمة / ترتيب بالسحب
class FieldsEditor extends StatelessWidget {
  final List<FieldItem> items;
  final VoidCallback onChanged;
  final String addText;

  const FieldsEditor(
      {super.key,
      required this.items,
      required this.onChanged,
      required this.addText});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorder: (o, n) {
            if (n > o) n -= 1;
            final it = items.removeAt(o);
            items.insert(n, it);
            onChanged();
          },
          children: [
            for (int i = 0; i < items.length; i++)
              Card(
                key: ValueKey(items[i].id),
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          children: [
                            TextField(
                              controller: items[i].label,
                              onChanged: (_) => onChanged(),
                              decoration: const InputDecoration(
                                labelText: 'اسم الخانة',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: items[i].value,
                              onChanged: (_) => onChanged(),
                              decoration: const InputDecoration(
                                labelText: 'القيمة',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'حذف الخانة',
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red),
                        onPressed: () {
                          items.removeAt(i);
                          onChanged();
                        },
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () {
              items.add(FieldItem(label: 'خانة جديدة'));
              onChanged();
            },
            icon: const Icon(Icons.add),
            label: Text(addText),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// الشاشة الرئيسية
// ---------------------------------------------------------------------------
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Widget _tile(BuildContext context, IconData icon, String title, String sub,
      Widget page) {
    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(icon,
                  size: 48, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(sub, style: const TextStyle(color: Colors.black54)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('بطاقات وشهادات')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 20),
            _tile(context, Icons.badge, 'بطاقة شخصية افتراضية',
                'صمم بطاقتك بالخانات اللي تختارها', const IdCardScreen()),
            _tile(context, Icons.workspace_premium, 'شهادة تقدير',
                'عدّل كل شيء واحفظها كصورة', const CertificateScreen()),
            _tile(
                context,
                Icons.verified,
                'ختم / علامة مائية',
                'صمم ختمك مرة واحدة وضيفه على الصور والبطاقة والشهادة',
                const StampScreen()),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// قسم البطاقة الشخصية الافتراضية
// ---------------------------------------------------------------------------
class IdCardScreen extends StatefulWidget {
  const IdCardScreen({super.key});

  @override
  State<IdCardScreen> createState() => _IdCardScreenState();
}

class _IdCardScreenState extends State<IdCardScreen> {
  static const _prefKey = 'id_card_v2';

  final _key = GlobalKey();
  final _title = TextEditingController(text: 'بطاقة تعريف شخصية');
  List<FieldItem> _fields = _defaultFields();
  String? _photoPath;
  bool _showPhoto = true;
  bool _photoOnRight = false;
  Color _main = kSwatches[0];
  String? _bgPath;
  double _bgOpacity = 0.6;

  // الختم
  StampStyle _stStyle = const StampStyle();
  bool _stampOn = false;
  double _stX = 0.8;
  double _stY = 0.75;
  double _stSize = 0.35;
  double _stRot = -0.2;

  static List<FieldItem> _defaultFields() => [
        FieldItem(label: 'الاسم'),
        FieldItem(label: 'اسم الأم'),
        FieldItem(label: 'العمر'),
        FieldItem(label: 'الوظيفة'),
        FieldItem(label: 'العنوان'),
        FieldItem(label: 'الرقم'),
      ];

  @override
  void initState() {
    super.initState();
    _load();
    loadStampStyle().then((s) {
      if (mounted) setState(() => _stStyle = s);
    });
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final j = await loadConfig(_prefKey);
    if (j == null || !mounted) return;
    setState(() {
      _title.text = (j['title'] ?? _title.text) as String;
      _showPhoto = (j['showPhoto'] ?? true) as bool;
      _photoOnRight = (j['photoRight'] ?? false) as bool;
      _main = Color((j['main'] as int?) ?? kSwatches[0].toARGB32());
      _photoPath = existingPath(j['photo']);
      _bgPath = existingPath(j['bg']);
      _bgOpacity = ((j['bgOp'] ?? 0.6) as num).toDouble();
      _stampOn = (j['stampOn'] ?? false) as bool;
      _stX = ((j['stX'] ?? 0.8) as num).toDouble();
      _stY = ((j['stY'] ?? 0.75) as num).toDouble();
      _stSize = ((j['stSize'] ?? 0.35) as num).toDouble();
      _stRot = ((j['stRot'] ?? -0.2) as num).toDouble();
      final list = (j['fields'] as List?)
          ?.map((e) => FieldItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (list != null) _fields = list;
    });
  }

  void _persist() {
    saveConfig(_prefKey, {
      'title': _title.text,
      'showPhoto': _showPhoto,
      'photoRight': _photoOnRight,
      'photo': _photoPath,
      'main': _main.toARGB32(),
      'bg': _bgPath,
      'bgOp': _bgOpacity,
      'stampOn': _stampOn,
      'stX': _stX,
      'stY': _stY,
      'stSize': _stSize,
      'stRot': _stRot,
      'fields': _fields.map((f) => f.toJson()).toList(),
    });
  }

  void _changed() {
    setState(() {});
    _persist();
  }

  Future<void> _pickPhoto() async {
    final p = await pickImagePath();
    if (p != null) {
      _photoPath = p;
      _changed();
    }
  }

  Future<void> _pickBg() async {
    final p = await pickImagePath();
    if (p != null) {
      _bgPath = p;
      _changed();
    }
  }

  void _resetStampPlace() {
    _stX = 0.8;
    _stY = 0.75;
    _stSize = _stStyle.size;
    _stRot = _stStyle.rotation;
  }

  void _addStamp() {
    _stampOn = true;
    _resetStampPlace();
    _changed();
  }

  Future<void> _reset() async {
    final ok = await confirmDialog(
        context, 'هترجع البطاقة للتصميم الأصلي وتتمسح كل تعديلاتك. متأكد؟');
    if (!ok) return;
    await clearConfig(_prefKey);
    setState(() {
      _title.text = 'بطاقة تعريف شخصية';
      _fields = _defaultFields();
      _photoPath = null;
      _showPhoto = true;
      _photoOnRight = false;
      _main = kSwatches[0];
      _bgPath = null;
      _bgOpacity = 0.6;
      _stampOn = false;
      _resetStampPlace();
    });
  }

  String _v(TextEditingController c) =>
      c.text.trim().isEmpty ? '—' : c.text.trim();

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label.isNotEmpty)
            SizedBox(
              width: 78,
              child: Text('$label:',
                  style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF3F4F5E),
                      fontWeight: FontWeight.w700)),
            ),
          Expanded(
            child: Text(value,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 14.5,
                    color: Color(0xFF0D1B2A),
                    fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _card() {
    final bg1 = Color.lerp(_main, Colors.white, 0.9)!;
    final bg2 = Color.lerp(_main, Colors.white, 0.78)!;

    final fieldsCol = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final f in _fields) _row(f.label.text.trim(), _v(f.value)),
      ],
    );

    final photoBox = Container(
      width: 95,
      height: 120,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _main, width: 2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: _photoPath == null
            ? const Icon(Icons.person, size: 60, color: Color(0xFF9FB3C4))
            : Image.file(File(_photoPath!), fit: BoxFit.cover),
      ),
    );

    final List<Widget> rowChildren = _showPhoto
        ? (_photoOnRight
            ? [photoBox, const SizedBox(width: 12), Expanded(child: fieldsCol)]
            : [Expanded(child: fieldsCol), const SizedBox(width: 12), photoBox])
        : [Expanded(child: fieldsCol)];

    return RepaintBoundary(
      key: _key,
      child: FittedBox(
        child: SizedBox(
          width: 420,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _main, width: 3),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [bg1, bg2],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                      ),
                    ),
                  ),
                  if (_bgPath != null)
                    Positioned.fill(
                      child: Opacity(
                        opacity: _bgOpacity,
                        child: Image.file(File(_bgPath!), fit: BoxFit.cover),
                      ),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 265),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _title.text.trim().isEmpty
                              ? const SizedBox(height: 8)
                              : Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  alignment: Alignment.center,
                                  color: _main,
                                  child: Text(_title.text.trim(),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold)),
                                ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: rowChildren,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_stampOn)
                    StampOverlay(
                      style: _stStyle,
                      x: _stX,
                      y: _stY,
                      size: _stSize,
                      rotation: _stRot,
                      onChange: (x, y, s, r) => setState(() {
                        _stX = x;
                        _stY = y;
                        _stSize = s;
                        _stRot = r;
                      }),
                      onEnd: _persist,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('بطاقة شخصية افتراضية')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _card(),
            const SizedBox(height: 12),
            sectionTitle('عنوان البطاقة'),
            buildField(_title, 'عنوان البطاقة (سيبه فاضي لو مش عايزه)',
                onChanged: (_) => _changed()),
            sectionTitle('الصورة الشخصية'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('إظهار مكان الصورة'),
              value: _showPhoto,
              onChanged: (v) {
                _showPhoto = v;
                _changed();
              },
            ),
            if (_showPhoto) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الصورة على اليمين'),
                value: _photoOnRight,
                onChanged: (v) {
                  _photoOnRight = v;
                  _changed();
                },
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickPhoto,
                      icon: const Icon(Icons.add_a_photo),
                      label: const Text('اختيار الصورة'),
                    ),
                  ),
                  if (_photoPath != null) ...[
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        _photoPath = null;
                        _changed();
                      },
                      icon: const Icon(Icons.close),
                      label: const Text('إزالة'),
                    ),
                  ],
                ],
              ),
            ],
            sectionTitle('اللون'),
            ColorRow(
              title: 'لون البطاقة',
              selected: _main,
              onPick: (c) {
                _main = c;
                _changed();
              },
            ),
            sectionTitle('خلفية البطاقة'),
            BgControls(
              path: _bgPath,
              opacity: _bgOpacity,
              onPick: _pickBg,
              onRemove: () {
                _bgPath = null;
                _changed();
              },
              onOpacity: (v) => setState(() => _bgOpacity = v),
              onOpacityEnd: _persist,
            ),
            sectionTitle('الختم'),
            StampControls(
              on: _stampOn,
              tile: _stStyle.tile,
              onAdd: _addStamp,
              onRemove: () {
                _stampOn = false;
                _changed();
              },
              onReset: () {
                _resetStampPlace();
                _changed();
              },
            ),
            sectionTitle('خانات البطاقة'),
            FieldsEditor(
              items: _fields,
              addText: 'إضافة خانة',
              onChanged: _changed,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => saveBoundaryToGallery(context, _key, 'id_card'),
              icon: const Icon(Icons.save_alt),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child:
                    Text('حفظ البطاقة كصورة', style: TextStyle(fontSize: 16)),
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.restart_alt),
              label: const Text('إرجاع التصميم الأصلي'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// قسم شهادة التقدير
// ---------------------------------------------------------------------------
class CertificateScreen extends StatefulWidget {
  const CertificateScreen({super.key});

  @override
  State<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends State<CertificateScreen> {
  static const _prefKey = 'certificate_v2';
  static const _defaultBody = 'وذلك تقديرًا لجهوده المتميزة وعطائه المستمر';

  final _key = GlobalKey();
  final _title = TextEditingController(text: 'شهادة تقدير');
  final _intro = TextEditingController(text: 'تُمنح هذه الشهادة إلى');
  final _name = TextEditingController();
  final _body = TextEditingController(text: _defaultBody);
  List<FieldItem> _extras = _defaultExtras();
  Color _color = const Color(0xFFB8860B);

  // 0 = أيقونة الشهادة، 1 = مكان صورة، 2 = بدون
  int _topMode = 1;
  String? _imgPath;
  bool _imgCircle = true;
  double _imgSize = 100;

  String? _bgPath;
  double _bgOpacity = 0.5;

  // الختم
  StampStyle _stStyle = const StampStyle();
  bool _stampOn = false;
  double _stX = 0.8;
  double _stY = 0.75;
  double _stSize = 0.35;
  double _stRot = -0.2;

  static List<FieldItem> _defaultExtras() {
    final n = DateTime.now();
    return [
      FieldItem(label: 'التاريخ', value: '${n.year}/${n.month}/${n.day}'),
      FieldItem(label: 'المُصدِر / التوقيع'),
    ];
  }

  @override
  void initState() {
    super.initState();
    _load();
    loadStampStyle().then((s) {
      if (mounted) setState(() => _stStyle = s);
    });
  }

  @override
  void dispose() {
    for (final c in [_title, _intro, _name, _body]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final j = await loadConfig(_prefKey);
    if (j == null || !mounted) return;
    setState(() {
      _title.text = (j['title'] ?? _title.text) as String;
      _intro.text = (j['intro'] ?? _intro.text) as String;
      _name.text = (j['name'] ?? '') as String;
      _body.text = (j['body'] ?? _body.text) as String;
      _color = Color((j['color'] as int?) ?? 0xFFB8860B);
      _topMode = (j['topMode'] ?? 1) as int;
      _imgPath = existingPath(j['img']);
      _imgCircle = (j['imgCircle'] ?? true) as bool;
      _imgSize = ((j['imgSize'] ?? 100) as num).toDouble();
      _bgPath = existingPath(j['bg']);
      _bgOpacity = ((j['bgOp'] ?? 0.5) as num).toDouble();
      _stampOn = (j['stampOn'] ?? false) as bool;
      _stX = ((j['stX'] ?? 0.8) as num).toDouble();
      _stY = ((j['stY'] ?? 0.75) as num).toDouble();
      _stSize = ((j['stSize'] ?? 0.35) as num).toDouble();
      _stRot = ((j['stRot'] ?? -0.2) as num).toDouble();
      final list = (j['extras'] as List?)
          ?.map((e) => FieldItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (list != null) _extras = list;
    });
  }

  void _persist() {
    saveConfig(_prefKey, {
      'title': _title.text,
      'intro': _intro.text,
      'name': _name.text,
      'body': _body.text,
      'color': _color.toARGB32(),
      'topMode': _topMode,
      'img': _imgPath,
      'imgCircle': _imgCircle,
      'imgSize': _imgSize,
      'bg': _bgPath,
      'bgOp': _bgOpacity,
      'stampOn': _stampOn,
      'stX': _stX,
      'stY': _stY,
      'stSize': _stSize,
      'stRot': _stRot,
      'extras': _extras.map((f) => f.toJson()).toList(),
    });
  }

  void _changed() {
    setState(() {});
    _persist();
  }

  Future<void> _pickImg() async {
    final p = await pickImagePath();
    if (p != null) {
      _imgPath = p;
      _changed();
    }
  }

  Future<void> _pickBg() async {
    final p = await pickImagePath();
    if (p != null) {
      _bgPath = p;
      _changed();
    }
  }

  void _resetStampPlace() {
    _stX = 0.8;
    _stY = 0.75;
    _stSize = _stStyle.size;
    _stRot = _stStyle.rotation;
  }

  void _addStamp() {
    _stampOn = true;
    _resetStampPlace();
    _changed();
  }

  Future<void> _reset() async {
    final ok = await confirmDialog(
        context, 'هترجع الشهادة للتصميم الأصلي وتتمسح كل تعديلاتك. متأكد؟');
    if (!ok) return;
    await clearConfig(_prefKey);
    setState(() {
      _title.text = 'شهادة تقدير';
      _intro.text = 'تُمنح هذه الشهادة إلى';
      _name.text = '';
      _body.text = _defaultBody;
      _extras = _defaultExtras();
      _color = const Color(0xFFB8860B);
      _topMode = 1;
      _imgPath = null;
      _imgCircle = true;
      _imgSize = 100;
      _bgPath = null;
      _bgOpacity = 0.5;
      _stampOn = false;
      _resetStampPlace();
    });
  }

  /// مكان الصورة في الشهادة (فاضي لحد ما تضيف صورة)
  Widget _slot(Color c) {
    final Widget content = _imgPath == null
        ? Center(
            child: Icon(Icons.add_photo_alternate_outlined,
                size: _imgSize * 0.45, color: c),
          )
        : Image.file(File(_imgPath!),
            width: _imgSize, height: _imgSize, fit: BoxFit.cover);

    return Container(
      width: _imgSize,
      height: _imgSize,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.7),
        shape: _imgCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: _imgCircle ? null : BorderRadius.circular(12),
        border: Border.all(color: c, width: 3),
      ),
      child: _imgCircle
          ? ClipOval(child: content)
          : ClipRRect(borderRadius: BorderRadius.circular(9), child: content),
    );
  }

  Widget _certificate() {
    final c = _color;
    final dark = Color.lerp(c, Colors.black, 0.5)!;
    final paper = Color.lerp(c, Colors.white, 0.94)!;
    final name = _name.text.trim();
    final body = _body.text.trim();

    return RepaintBoundary(
      key: _key,
      child: FittedBox(
        child: SizedBox(
          width: 620,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(child: ColoredBox(color: paper)),
              if (_bgPath != null)
                Positioned.fill(
                  child: Opacity(
                    opacity: _bgOpacity,
                    child: Image.file(File(_bgPath!), fit: BoxFit.cover),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Container(
                  decoration:
                      BoxDecoration(border: Border.all(color: c, width: 5)),
                  padding: const EdgeInsets.all(6),
                  child: Container(
                    decoration:
                        BoxDecoration(border: Border.all(color: c, width: 1.5)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 30, vertical: 18),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 360),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_topMode == 0)
                                Icon(Icons.workspace_premium,
                                    size: 56, color: c),
                              if (_topMode == 1)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _slot(c),
                                ),
                              if (_title.text.trim().isNotEmpty)
                                Text(_title.text.trim(),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 38,
                                        fontWeight: FontWeight.bold,
                                        color: dark)),
                              const SizedBox(height: 10),
                              if (_intro.text.trim().isNotEmpty)
                                Text(_intro.text.trim(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontSize: 18,
                                        color: Color(0xFF444444))),
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.only(bottom: 4),
                                decoration: BoxDecoration(
                                  border: Border(
                                      bottom: BorderSide(color: c, width: 1.5)),
                                ),
                                child: Text(
                                    name.isEmpty ? '................' : name,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 30,
                                        fontWeight: FontWeight.bold,
                                        color: dark)),
                              ),
                            ],
                          ),
                          body.isEmpty
                              ? const SizedBox(height: 20)
                              : Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  child: Text(body,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          fontSize: 19,
                                          height: 1.6,
                                          color: Color(0xFF333333))),
                                ),
                          _extras.isEmpty
                              ? const SizedBox.shrink()
                              : SizedBox(
                                  width: double.infinity,
                                  child: Wrap(
                                    alignment: WrapAlignment.spaceEvenly,
                                    runSpacing: 12,
                                    spacing: 24,
                                    children: [
                                      for (final f in _extras)
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (f.label.text.trim().isNotEmpty)
                                              Text(f.label.text.trim(),
                                                  style: const TextStyle(
                                                      fontSize: 13,
                                                      color:
                                                          Color(0xFF777777))),
                                            Text(
                                                f.value.text.trim().isEmpty
                                                    ? '................'
                                                    : f.value.text.trim(),
                                                style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight:
                                                        FontWeight.bold)),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (_stampOn)
                StampOverlay(
                  style: _stStyle,
                  x: _stX,
                  y: _stY,
                  size: _stSize,
                  rotation: _stRot,
                  onChange: (x, y, s, r) => setState(() {
                    _stX = x;
                    _stY = y;
                    _stSize = s;
                    _stRot = r;
                  }),
                  onEnd: _persist,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeChip(String label, int value) {
    return ChoiceChip(
      label: Text(label),
      selected: _topMode == value,
      onSelected: (_) {
        _topMode = value;
        _changed();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('شهادة تقدير')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _certificate(),
            const SizedBox(height: 12),
            sectionTitle('النصوص الأساسية'),
            buildField(_title, 'عنوان الشهادة', onChanged: (_) => _changed()),
            buildField(_intro, 'سطر المقدمة', onChanged: (_) => _changed()),
            buildField(_name, 'اسم المُكرَّم', onChanged: (_) => _changed()),
            buildField(_body, 'نص التقدير (سبب التكريم)',
                maxLines: 3, onChanged: (_) => _changed()),
            sectionTitle('اللون'),
            ColorRow(
              title: 'لون الشهادة',
              selected: _color,
              onPick: (c) {
                _color = c;
                _changed();
              },
            ),
            sectionTitle('الجزء العلوي في الشهادة'),
            Wrap(
              spacing: 10,
              children: [
                _modeChip('مكان صورة', 1),
                _modeChip('أيقونة الشهادة', 0),
                _modeChip('بدون', 2),
              ],
            ),
            if (_topMode == 1) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickImg,
                      icon: const Icon(Icons.add_photo_alternate),
                      label: Text(
                          _imgPath == null ? 'إضافة صورة' : 'تغيير الصورة'),
                    ),
                  ),
                  if (_imgPath != null) ...[
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        _imgPath = null;
                        _changed();
                      },
                      icon: const Icon(Icons.close),
                      label: const Text('إزالة'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                children: [
                  ChoiceChip(
                    label: const Text('دائرة'),
                    selected: _imgCircle,
                    onSelected: (_) {
                      _imgCircle = true;
                      _changed();
                    },
                  ),
                  ChoiceChip(
                    label: const Text('مربع'),
                    selected: !_imgCircle,
                    onSelected: (_) {
                      _imgCircle = false;
                      _changed();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text('حجم الصورة',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              Slider(
                value: _imgSize.clamp(60, 180).toDouble(),
                min: 60,
                max: 180,
                onChanged: (v) => setState(() => _imgSize = v),
                onChangeEnd: (_) => _persist(),
              ),
            ],
            sectionTitle('خلفية الشهادة'),
            BgControls(
              path: _bgPath,
              opacity: _bgOpacity,
              onPick: _pickBg,
              onRemove: () {
                _bgPath = null;
                _changed();
              },
              onOpacity: (v) => setState(() => _bgOpacity = v),
              onOpacityEnd: _persist,
            ),
            sectionTitle('الختم'),
            StampControls(
              on: _stampOn,
              tile: _stStyle.tile,
              onAdd: _addStamp,
              onRemove: () {
                _stampOn = false;
                _changed();
              },
              onReset: () {
                _resetStampPlace();
                _changed();
              },
            ),
            sectionTitle('الخانات اللي تحت (التاريخ والتوقيع وغيرها)'),
            FieldsEditor(
              items: _extras,
              addText: 'إضافة خانة',
              onChanged: _changed,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () =>
                  saveBoundaryToGallery(context, _key, 'certificate'),
              icon: const Icon(Icons.save_alt),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child:
                    Text('حفظ الشهادة كصورة', style: TextStyle(fontSize: 16)),
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.restart_alt),
              label: const Text('إرجاع التصميم الأصلي'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// تصميم الختم
// ---------------------------------------------------------------------------
/// أبعاد الختم حسب الشكل (0 دائرة، 1 مستطيل، 2 كبسولة)
Size stampBox(double base, int shape) {
  switch (shape) {
    case 1:
      return Size(base * 1.5, base * 0.8);
    case 2:
      return Size(base * 1.6, base * 0.7);
    default:
      return Size(base, base);
  }
}

class StampView extends StatelessWidget {
  final double base;
  final int shape;
  final Color color;
  final double border;
  final String top;
  final String main;
  final String bottom;

  const StampView({
    super.key,
    required this.base,
    required this.shape,
    required this.color,
    required this.border,
    required this.top,
    required this.main,
    required this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    final box = stampBox(base, shape);
    final bw = (border * base / 150).clamp(1.0, 40.0).toDouble();

    final BorderRadius? outerRadius = shape == 0
        ? null
        : BorderRadius.circular(shape == 1 ? base * 0.09 : 999);
    final BorderRadius? innerRadius = shape == 0
        ? null
        : BorderRadius.circular(shape == 1 ? base * 0.06 : 999);
    final boxShape = shape == 0 ? BoxShape.circle : BoxShape.rectangle;

    final hPad =
        shape == 0 ? base * 0.17 : (shape == 1 ? base * 0.1 : base * 0.22);
    final vPad = shape == 0 ? base * 0.17 : base * 0.06;

    Widget line(String t, double fs, FontWeight w) => Padding(
          padding: EdgeInsets.symmetric(vertical: base * 0.01),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(t,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: color, fontSize: fs, fontWeight: w, height: 1.2)),
          ),
        );

    Widget divider() => Container(
          height: (bw * 0.5).clamp(1.0, 10.0).toDouble(),
          width: base * 0.35,
          margin: EdgeInsets.symmetric(vertical: base * 0.015),
          color: color,
        );

    final texts = <Widget>[];
    final items = <Widget>[];
    if (top.trim().isNotEmpty) {
      items.add(line(top.trim(), base * 0.105, FontWeight.w600));
    }
    if (main.trim().isNotEmpty) {
      items.add(line(main.trim(), base * 0.2, FontWeight.w900));
    }
    if (bottom.trim().isNotEmpty) {
      items.add(line(bottom.trim(), base * 0.105, FontWeight.w600));
    }
    for (int i = 0; i < items.length; i++) {
      if (i > 0) texts.add(divider());
      texts.add(items[i]);
    }

    return SizedBox(
      width: box.width,
      height: box.height,
      child: Container(
        padding: EdgeInsets.all(bw * 1.8),
        decoration: BoxDecoration(
          shape: boxShape,
          borderRadius: outerRadius,
          border: Border.all(color: color, width: bw),
        ),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
          decoration: BoxDecoration(
            shape: boxShape,
            borderRadius: innerRadius,
            border: Border.all(color: color, width: bw * 0.45),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: texts,
            ),
          ),
        ),
      ),
    );
  }
}

/// طبقة الختم فوق البطاقة / الشهادة (تتحرك بالسحب وتتكبّر وتدور بإصبعين)
class StampOverlay extends StatefulWidget {
  final StampStyle style;
  final double x;
  final double y;
  final double size;
  final double rotation;
  final void Function(double x, double y, double size, double rotation)
      onChange;
  final VoidCallback onEnd;

  const StampOverlay({
    super.key,
    required this.style,
    required this.x,
    required this.y,
    required this.size,
    required this.rotation,
    required this.onChange,
    required this.onEnd,
  });

  @override
  State<StampOverlay> createState() => _StampOverlayState();
}

class _StampOverlayState extends State<StampOverlay> {
  final _boxKey = GlobalKey();
  Offset _grab = Offset.zero;
  double _startSize = 0.35;
  double _startRot = 0;

  Offset? _local(Offset global) {
    final ro = _boxKey.currentContext?.findRenderObject();
    if (ro is! RenderBox) return null;
    return ro.globalToLocal(global);
  }

  Widget _stamp(double base) {
    final s = widget.style;
    return Opacity(
      opacity: s.opacity,
      child: Transform.rotate(
        angle: widget.rotation,
        child: StampView(
          base: base,
          shape: s.shape,
          color: s.color,
          border: s.border,
          top: s.top,
          main: s.main,
          bottom: s.bottom,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.style;
    return Positioned.fill(
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        final base = w * widget.size;
        final box = stampBox(base, s.shape);

        if (s.tile) {
          final stepX = box.width * 1.5;
          final stepY = box.height * 1.8;
          final items = <Widget>[];
          int j = 0;
          for (double y = -box.height * 0.5;
              y < h + box.height;
              y += stepY, j++) {
            final shift = j.isOdd ? stepX / 2 : 0.0;
            for (double x = -stepX + shift; x < w + stepX; x += stepX) {
              items.add(Positioned(left: x, top: y, child: _stamp(base)));
            }
          }
          return IgnorePointer(
            child: Stack(clipBehavior: Clip.hardEdge, children: items),
          );
        }

        return Stack(
          key: _boxKey,
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: widget.x * w - box.width / 2,
              top: widget.y * h - box.height / 2,
              child: GestureDetector(
                onScaleStart: (d) {
                  final p = _local(d.focalPoint);
                  if (p != null) {
                    _grab = p - Offset(widget.x * w, widget.y * h);
                  }
                  _startSize = widget.size;
                  _startRot = widget.rotation;
                },
                onScaleUpdate: (d) {
                  final p = _local(d.focalPoint);
                  if (p == null) return;
                  final center = p - _grab;
                  double sz = widget.size;
                  double rot = widget.rotation;
                  if (d.pointerCount >= 2) {
                    sz = (_startSize * d.scale).clamp(0.1, 0.9).toDouble();
                    rot = _startRot + d.rotation;
                  }
                  widget.onChange(
                    (center.dx / w).clamp(0.0, 1.0).toDouble(),
                    (center.dy / h).clamp(0.0, 1.0).toDouble(),
                    sz,
                    rot,
                  );
                },
                onScaleEnd: (_) => widget.onEnd(),
                child: _stamp(base),
              ),
            ),
          ],
        );
      }),
    );
  }
}

// ---------------------------------------------------------------------------
// قسم الختم / العلامة المائية
// ---------------------------------------------------------------------------
class StampScreen extends StatefulWidget {
  const StampScreen({super.key});

  @override
  State<StampScreen> createState() => _StampScreenState();
}

class _StampScreenState extends State<StampScreen> {
  final _key = GlobalKey();

  String? _imagePath;
  double _imgW = 0;
  double _imgH = 0;
  bool _added = false;

  final _top = TextEditingController(text: 'معتمد');
  final _main = TextEditingController(text: 'ختم');
  final _bottom = TextEditingController();
  int _shape = 0;
  Color _color = const Color(0xFFB71C1C);
  double _border = 4;
  double _size = 0.35;
  double _rotation = -0.2;
  double _opacity = 0.85;
  bool _tile = false;
  Offset _pos = const Offset(0.5, 0.5);

  double _startSize = 0.35;
  double _startRot = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_top, _main, _bottom]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final j = await loadConfig(kStampPrefKey);
    if (j == null || !mounted) return;
    setState(() {
      _top.text = (j['top'] ?? _top.text) as String;
      _main.text = (j['main'] ?? _main.text) as String;
      _bottom.text = (j['bottom'] ?? '') as String;
      _shape = (j['shape'] ?? 0) as int;
      _color = Color((j['color'] as int?) ?? 0xFFB71C1C);
      _border = ((j['border'] ?? 4) as num).toDouble();
      _size = ((j['size'] ?? 0.35) as num).toDouble();
      _rotation = ((j['rotation'] ?? -0.2) as num).toDouble();
      _opacity = ((j['opacity'] ?? 0.85) as num).toDouble();
      _tile = (j['tile'] ?? false) as bool;
    });
  }

  void _persist() {
    saveConfig(kStampPrefKey, {
      'top': _top.text,
      'main': _main.text,
      'bottom': _bottom.text,
      'shape': _shape,
      'color': _color.toARGB32(),
      'border': _border,
      'size': _size,
      'rotation': _rotation,
      'opacity': _opacity,
      'tile': _tile,
    });
  }

  void _changed() {
    setState(() {});
    _persist();
  }

  Future<void> _pickImage() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await pickImagePath();
      if (path == null) return;
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final w = frame.image.width.toDouble();
      final h = frame.image.height.toDouble();
      frame.image.dispose();
      codec.dispose();
      if (!mounted) return;
      setState(() {
        _imagePath = path;
        _imgW = w;
        _imgH = h;
        _added = false;
        _pos = const Offset(0.5, 0.5);
      });
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر فتح الصورة: $e')));
    }
  }

  Future<void> _resetStamp() async {
    final ok = await confirmDialog(
        context, 'هترجع الختم للتصميم الأصلي وتتمسح تعديلاتك عليه. متأكد؟');
    if (!ok) return;
    await clearConfig(kStampPrefKey);
    setState(() {
      _top.text = 'معتمد';
      _main.text = 'ختم';
      _bottom.text = '';
      _shape = 0;
      _color = const Color(0xFFB71C1C);
      _border = 4;
      _size = 0.35;
      _rotation = -0.2;
      _opacity = 0.85;
      _tile = false;
      _pos = const Offset(0.5, 0.5);
    });
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ctx = _key.currentContext;
      if (ctx == null) {
        messenger.showSnackBar(const SnackBar(
            content: Text('الصورة مش ظاهرة حاليًا، اطلع لفوق وجرّب تاني')));
        return;
      }
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary;
      final ratio = (_imgW / boundary.size.width).clamp(1.0, 5.0).toDouble();
      final ui.Image image = await boundary.toImage(pixelRatio: ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = data!.buffer.asUint8List();
      await Gal.putImageBytes(bytes,
          name: 'stamped_${DateTime.now().millisecondsSinceEpoch}');
      messenger.showSnackBar(
          const SnackBar(content: Text('تم حفظ الصورة بالختم في المعرض ✅')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e')));
    }
  }

  Widget _stampWidget(double base) {
    return Opacity(
      opacity: _opacity,
      child: Transform.rotate(
        angle: _rotation,
        child: StampView(
          base: base,
          shape: _shape,
          color: _color,
          border: _border,
          top: _top.text,
          main: _main.text,
          bottom: _bottom.text,
        ),
      ),
    );
  }

  Widget _tiled(double w, double h, Size box, double base) {
    final stepX = box.width * 1.5;
    final stepY = box.height * 1.8;
    final items = <Widget>[];
    int j = 0;
    for (double y = -box.height * 0.5; y < h + box.height; y += stepY, j++) {
      final shift = j.isOdd ? stepX / 2 : 0.0;
      for (double x = -stepX + shift; x < w + stepX; x += stepX) {
        items.add(Positioned(left: x, top: y, child: _stampWidget(base)));
      }
    }
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(clipBehavior: Clip.hardEdge, children: items),
      ),
    );
  }

  Widget _preview() {
    return RepaintBoundary(
      key: _key,
      child: AspectRatio(
        aspectRatio: _imgW / _imgH,
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          final h = c.maxHeight;
          final base = w * _size;
          final box = stampBox(base, _shape);

          final children = <Widget>[
            Positioned.fill(
              child: Image.file(File(_imagePath!), fit: BoxFit.fill),
            ),
          ];

          if (_added && _tile) {
            children.add(_tiled(w, h, box, base));
          } else if (_added) {
            children.add(
              Positioned(
                left: _pos.dx * w - box.width / 2,
                top: _pos.dy * h - box.height / 2,
                child: GestureDetector(
                  onScaleStart: (_) {
                    _startSize = _size;
                    _startRot = _rotation;
                  },
                  onScaleUpdate: (d) {
                    setState(() {
                      _pos = Offset(
                        (_pos.dx + d.focalPointDelta.dx / w).clamp(0.0, 1.0),
                        (_pos.dy + d.focalPointDelta.dy / h).clamp(0.0, 1.0),
                      );
                      if (d.pointerCount >= 2) {
                        _size = (_startSize * d.scale).clamp(0.1, 0.9);
                        _rotation = _startRot + d.rotation;
                      }
                    });
                  },
                  onScaleEnd: (_) => _persist(),
                  child: _stampWidget(base),
                ),
              ),
            );
          }

          return Stack(clipBehavior: Clip.hardEdge, children: children);
        }),
      ),
    );
  }

  Widget _slider(String label, double v, double min, double max,
      ValueChanged<double> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        Slider(
          value: v.clamp(min, max).toDouble(),
          min: min,
          max: max,
          onChanged: onChanged,
          onChangeEnd: (_) => _persist(),
        ),
      ],
    );
  }

  Widget _shapeChip(String label, int value) {
    return ChoiceChip(
      label: Text(label),
      selected: _shape == value,
      onSelected: (_) {
        _shape = value;
        _changed();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = _imagePath != null && _imgW > 0 && _imgH > 0;

    return Scaffold(
      appBar: AppBar(title: const Text('ختم / علامة مائية')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!hasImage)
              Container(
                height: 200,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('اختار صورة عشان تضيف عليها الختم',
                    style: TextStyle(fontSize: 16)),
              )
            else
              _preview(),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.photo_library),
              label: Text(hasImage ? 'تغيير الصورة' : 'اختيار صورة من المعرض'),
            ),
            if (hasImage && !_added) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  _added = true;
                  _changed();
                },
                icon: const Icon(Icons.verified),
                label: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('إضافة الختم', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
            if (hasImage && _added) ...[
              const SizedBox(height: 8),
              Text(
                _tile
                    ? 'الختم متكرر على كامل الصورة كعلامة مائية.'
                    : 'اسحب الختم بإصبعك لتحريكه، وبإصبعين تكبّره وتدوّره.',
                style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 4),
              const Text(
                'تصميم الختم بيتحفظ تلقائي، وتقدر تضيفه على البطاقة والشهادة بزرار "إضافة الختم".',
                style: TextStyle(color: Colors.black54),
              ),
              sectionTitle('نص الختم'),
              buildField(_top, 'السطر العلوي (اختياري)',
                  onChanged: (_) => _changed()),
              buildField(_main, 'النص الرئيسي', onChanged: (_) => _changed()),
              buildField(_bottom, 'السطر السفلي (اختياري)',
                  onChanged: (_) => _changed()),
              sectionTitle('شكل الختم'),
              Wrap(
                spacing: 10,
                children: [
                  _shapeChip('دائرة', 0),
                  _shapeChip('مستطيل', 1),
                  _shapeChip('كبسولة', 2),
                ],
              ),
              const SizedBox(height: 8),
              ColorRow(
                title: 'لون الختم',
                selected: _color,
                onPick: (c) {
                  _color = c;
                  _changed();
                },
              ),
              _slider(
                  'الحجم', _size, 0.1, 0.9, (v) => setState(() => _size = v)),
              _slider('سمك الإطار', _border, 1, 10,
                  (v) => setState(() => _border = v)),
              _slider('الشفافية', _opacity, 0.15, 1,
                  (v) => setState(() => _opacity = v)),
              _slider(
                'الدوران',
                _rotation * 180 / math.pi,
                -180,
                180,
                (v) => setState(() => _rotation = v * math.pi / 180),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تكرار الختم على كامل الصورة (علامة مائية)'),
                value: _tile,
                onChanged: (v) {
                  _tile = v;
                  _changed();
                },
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save_alt),
                label: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('حفظ الصورة بالختم',
                      style: TextStyle(fontSize: 16)),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () {
                        _added = false;
                        _changed();
                      },
                      icon: const Icon(Icons.close),
                      label: const Text('إزالة الختم'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: _resetStamp,
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('التصميم الأصلي'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}