import 'dart:convert';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final data = jsonDecode(await rootBundle.loadString('assets/data/scenes.json'));
  final prefs = await SharedPreferences.getInstance();
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Garamond'),
    home: Game(data['scenes'] as Map<String, dynamic>, prefs),
  ));
}

enum K { shot, clock, develop, code, match, order }

class Puzzle {
  const Puzzle(this.kind, this.text, this.hint, {this.target = '', this.photo = '', this.note = ''});
  final K kind;
  final String text, hint, target, photo, note;
}

const chapters = <List<Puzzle>>[
  [
    Puzzle(K.shot, 'Rumah Atmaja. Potret dulu pintunya.', 'Tekan kamera, lalu ketuk pintu di tengah.', photo: 'foto_rumah'),
    Puzzle(K.match, 'Cocokkan foto dengan rumah.', 'Geser dan cubit foto sampai pas di bingkai samar.', photo: 'foto_rumah', note: 'Pintu terbuka.'),
  ],
  [
    Puzzle(K.shot, 'Jam dinding terasa salah. Potret.', 'Potret jam di dinding.', target: 'jam_', photo: 'foto_jam_0915'),
    Puzzle(K.clock, 'Di foto pukul 9:15. Di dinding 2:40.', 'Ketuk jam, setel ke 9:15.', target: 'jam_', note: 'Laci terbuka.'),
    Puzzle(K.match, 'Ruangan ini masih mengingat.', 'Cocokkan foto ruang tamu.', photo: 'foto_ruang_tamu', note: 'Jalan ke dapur terbuka.'),
  ],
  [
    Puzzle(K.shot, 'Uap dari panci membentuk pola.', 'Potret kompor.', target: 'kompor', photo: 'foto_dapur_lama'),
    Puzzle(K.develop, 'Cuci foto uap itu.', 'Exposure sedang, contrast tinggi, tanpa negatif.', photo: 'foto_dapur_lama', note: 'Di foto muncul angka 372.'),
    Puzzle(K.code, 'Lemari terkunci tiga angka.', 'Angka dari hasil cuci: 372. Ketuk lemari.', target: 'lemari', note: 'Kunci kamar Mara.'),
  ],
  [
    Puzzle(K.shot, 'Cermin itu tidak memantulkan semuanya.', 'Potret cermin rias.', target: 'cermin', photo: 'foto_kamar'),
    Puzzle(K.develop, 'Baca lapisan tersembunyinya.', 'Nyalakan negatif, contrast tinggi.', photo: 'foto_kamar', note: 'Catatan Mara: “Tanggalnya tidak cocok.”'),
    Puzzle(K.match, 'Kembalikan kamar seperti dulu.', 'Cocokkan foto kamar.', photo: 'foto_kamar', note: 'Kamar gelap terbuka.'),
  ],
  [
    Puzzle(K.shot, 'Satu wajah hilang dari potret.', 'Potret bingkai di dinding.', target: 'potret', photo: 'foto_potret_hilang'),
    Puzzle(K.develop, 'Gabungkan negatif ganda.', 'Negatif menyala, exposure rendah, contrast tinggi.', photo: 'foto_potret_hilang', note: 'Bentuk sebuah pintu muncul.'),
    Puzzle(K.match, 'Tempatkan pintu yang terlupa.', 'Geser negatif ke bingkai samar.', photo: 'foto_lorong_loteng_negatif', note: 'Tangga loteng terbuka.'),
  ],
  [
    Puzzle(K.order, 'Susun empat memori. Ketuk kotak arsip.', 'Urutan: rumah, keluarga, kamar, potret yang hilang.', target: 'kotak'),
  ],
];
const order = ['foto_rumah', 'foto_keluarga', 'foto_kamar', 'foto_potret_hilang'];

class Game extends StatefulWidget {
  const Game(this.scenes, this.prefs, {super.key});
  final Map<String, dynamic> scenes;
  final SharedPreferences prefs;
  @override
  State<Game> createState() => _GameState();
}

class _GameState extends State<Game> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final sfx = AudioPlayer(), music = AudioPlayer();
  late final anim = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  bool splash = true, menu = true, camera = false, lens = false, matching = false;
  int chapter = 0, step = 0, film = 6, hint = 0;
  double volume = .7, textScale = 1;
  String message = '';
  final album = <String>{};
  Offset pos = const Offset(300, 300), startPos = Offset.zero, startFocal = Offset.zero;
  double scale = 1, rot = 0, startScale = 1, startRot = 0;

  Puzzle get p => chapters[chapter][step];
  List get layers => widget.scenes.values.elementAt(chapter)['layers'] as List;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    volume = widget.prefs.getDouble('vol') ?? .7;
    textScale = widget.prefs.getDouble('text') ?? 1;
    music.setReleaseMode(ReleaseMode.loop);
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (!mounted) return;
      setState(() => splash = false);
      track('tema_menu_loop');
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    s == AppLifecycleState.resumed ? music.resume() : music.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    anim.dispose();
    sfx.dispose();
    music.dispose();
    super.dispose();
  }

  void play(String n) => sfx.play(AssetSource('audio/sfx/$n.ogg'), volume: volume);
  void track(String n) => music.play(AssetSource('audio/musik/$n.ogg'), volume: volume * .6);
  void say(String m) => setState(() => message = m);

  void save() {
    widget.prefs.setInt('chapter', chapter);
    widget.prefs.setInt('step', step);
    widget.prefs.setStringList('album', album.toList());
  }

  void start(bool resume) {
    setState(() {
      chapter = resume ? widget.prefs.getInt('chapter') ?? 0 : 0;
      step = resume ? widget.prefs.getInt('step') ?? 0 : 0;
      album
        ..clear()
        ..addAll(resume ? widget.prefs.getStringList('album') ?? [] : []);
      menu = camera = lens = matching = false;
      film = 6;
      hint = 0;
      message = p.text;
    });
    track(chapter == 4 ? 'kamar_gelap_loop' : 'eksplorasi_loop');
  }

  void solve([String note = '']) {
    play('perspektif_terkunci');
    setState(() {
      matching = false;
      hint = 0;
      if (step + 1 < chapters[chapter].length) {
        step++;
      } else {
        chapter++;
        step = 0;
        film = 6;
        lens = false;
        track(chapter == 4 ? 'kamar_gelap_loop' : 'eksplorasi_loop');
      }
      message = '$note ${p.text}'.trim();
    });
    save();
  }

  void tap(String id) async {
    final hit = id.startsWith(p.target);
    if (camera) {
      if (film == 0) {
        play('film_habis');
        film = 6;
        return say('Film habis. Gulungan baru dipasang.');
      }
      film--;
      if (p.kind == K.shot && hit) {
        play('kamera_shutter');
        album.add(p.photo);
        camera = false;
        solve('Foto masuk Album.');
      } else {
        play('foto_tidak_valid');
        say('Tidak ada yang tertangkap.');
      }
      return;
    }
    play('ui_tap');
    if (!hit || p.target.isEmpty) return say('Tidak ada yang berubah.');
    if (p.kind == K.clock || p.kind == K.code) {
      final isClock = p.kind == K.clock;
      final ok = await showDialog<bool>(context: context, builder: (_) => Dial(isClock ? [12, 60] : [10, 10, 10], isClock ? [9, 15] : [3, 7, 2], isClock ? [2, 40] : [0, 0, 0]));
      if (ok == true) solve(p.note);
    } else if (p.kind == K.order) {
      final ok = await showDialog<bool>(context: context, builder: (_) => const Sorter());
      if (ok == true) ending();
    }
  }

  Future<void> ending() async {
    play('realitas_berubah');
    final restore = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(title: const Text('Foto terakhir'), actions: [
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Pulihkan Memori')),
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hapus Memori')),
      ]),
    );
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(content: Text(restore == true ? 'Rumah menjadi tenang. Mara kembali ke dalam potret. Di foto terakhir, seseorang berdiri di belakangmu.' : 'Semua foto tampak normal. Nama Mara tidak lagi ada di mana pun.')),
    );
    widget.prefs.remove('chapter');
    widget.prefs.remove('step');
    setState(() => menu = true);
    track('tema_menu_loop');
  }

  void openAlbum() {
    play('album_buka');
    showDialog(
      context: context,
      builder: (c) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: album.isEmpty
              ? const Text('Album masih kosong.')
              : Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final f in album)
                    GestureDetector(
                      onTap: () async {
                        Navigator.pop(c);
                        if (p.kind == K.develop && f == p.photo) {
                          final ok = await showDialog<bool>(context: context, builder: (_) => Darkroom(p));
                          if (ok == true) solve(p.note);
                        }
                      },
                      child: Image.asset('assets/art/foto/$f.png', width: 140),
                    ),
                ]),
        ),
      ),
    );
  }

  void settings() => showDialog(
        context: context,
        builder: (_) => StatefulBuilder(
          builder: (c, set) => AlertDialog(
            title: const Text('Pengaturan'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Volume'),
                Slider(value: volume, onChanged: (v) => set(() {
                  volume = v;
                  music.setVolume(v * .6);
                  widget.prefs.setDouble('vol', v);
                })),
                const Text('Ukuran teks'),
                Slider(value: textScale, min: .8, max: 1.6, onChanged: (v) {
                  set(() => textScale = v);
                  setState(() {});
                  widget.prefs.setDouble('text', v);
                }),
              ]),
            ),
            actions: [
              TextButton(onPressed: () {
                Navigator.pop(c);
                setState(() => menu = true);
              }, child: const Text('Menu Utama')),
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Lanjutkan')),
            ],
          ),
        ),
      );

  Widget icon(String n, double x, double y, VoidCallback f, {bool on = false}) => Positioned(
        left: x,
        top: y,
        child: GestureDetector(
          onTap: f,
          child: Container(
            width: 140,
            height: 140,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(shape: BoxShape.circle, color: on ? Colors.brown : Colors.black87),
            child: Image.asset('assets/ui/ikon/png/$n.png'),
          ),
        ),
      );

  Widget hotspot(String id, double x, double y, double w, double h, Widget child) =>
      Positioned(left: x, top: y, width: w, height: h, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => tap(id), child: child));

  Widget world() {
    final key = widget.scenes.keys.elementAt(chapter);
    return Stack(children: [
      Image.asset('assets/art/backgrounds/${key}_bg.png', width: 1920, height: 1080, fit: BoxFit.cover),
      if (chapter == 0) hotspot('pintu', 835, 300, 250, 600, Image.asset('assets/art/props/pintu.png')),
      for (final l in layers)
        hotspot(l['id'], (l['x'] as num).toDouble(), (l['y'] as num).toDouble(), (l['w'] as num).toDouble(), (l['h'] as num).toDouble(),
            Image.asset(l['id'].startsWith('jam_') && chapter == 1 && step > 1 ? 'assets/art/props/jam_0915.png' : 'assets/${l['sprite']}', fit: BoxFit.contain)),
      if (chapter == 2) Positioned(left: 620, top: 250, width: 420, height: 280, child: IgnorePointer(child: CustomPaint(painter: Steam(anim)))),
      IgnorePointer(
        child: Container(
          width: 1920,
          height: 1080,
          decoration: BoxDecoration(gradient: RadialGradient(radius: 1, colors: [chapter == 4 ? Colors.red.withAlpha(40) : Colors.transparent, Colors.black87])),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (splash) return Image.asset('assets/brand/splash.png', fit: BoxFit.cover);
    if (menu) {
      return Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/brand/splash.png', fit: BoxFit.cover),
          Align(
            alignment: const Alignment(0, .85),
            child: Wrap(spacing: 16, children: [
              FilledButton(onPressed: () => start(false), child: const Text('Mulai')),
              if (widget.prefs.containsKey('chapter')) FilledButton(onPressed: () => start(true), child: const Text('Lanjutkan')),
              FilledButton(onPressed: settings, child: const Text('Pengaturan')),
            ]),
          ),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: FittedBox(
          child: SizedBox(
            width: 1920,
            height: 1080,
            child: Stack(children: [
              ColorFiltered(colorFilter: lens ? filter(.5, .5, true) : filter(.5, .5, false), child: world()),
              if (lens && chapter == 1) IgnorePointer(child: Image.asset('assets/art/anomali/overlay_simbol_tersembunyi.png')),
              if (camera) IgnorePointer(child: Container(width: 1920, height: 1080, decoration: BoxDecoration(border: Border.all(color: Colors.white70, width: 24)), child: const Icon(Icons.filter_center_focus, size: 200, color: Colors.white38))),
              if (matching) ...matcher(),
              icon('pause', 40, 40, settings),
              icon('album', 1740, 40, openAlbum),
              icon('hint', 40, 900, () {
                play('hint_muncul');
                hint = min(hint + 1, 3);
                say(['Perhatikan: ${p.text}', 'Hubungkan foto di Album dengan benda di ruangan.', p.hint][hint - 1]);
              }),
              icon('lensa_negatif', 220, 900, () => setState(() => lens = !lens), on: lens),
              icon('kamera', 1740, 900, () => setState(() => camera = !camera), on: camera),
              if (p.kind == K.match && !matching) Positioned(right: 40, top: 480, child: FilledButton(onPressed: () {
                if (!album.contains(p.photo)) album.add(p.photo);
                setState(() {
                  matching = true;
                  camera = false;
                  pos = const Offset(200, 200);
                  scale = 1;
                  rot = 0;
                });
              }, child: const Text('Cocokkan', style: TextStyle(fontSize: 48)))),
              Positioned(left: 420, right: 420, bottom: 30, child: Container(
                padding: const EdgeInsets.all(20),
                color: Colors.black87,
                child: Text('$message\nFilm $film/6', textAlign: TextAlign.center, style: TextStyle(fontSize: 34 * textScale)),
              )),
            ]),
          ),
        ),
      ),
    );
  }

  List<Widget> matcher() {
    const goal = Offset(750, 360);
    Widget photo(double o) => Opacity(opacity: o, child: Image.asset('assets/art/foto/${p.photo}.png', width: 420, height: 360));
    return [
      Positioned(left: goal.dx, top: goal.dy, child: Transform.scale(scale: 1.4, child: photo(.2))),
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (d) {
            startPos = pos;
            startFocal = d.localFocalPoint;
            startScale = scale;
            startRot = rot;
          },
          onScaleUpdate: (d) => setState(() {
            pos = startPos + d.localFocalPoint - startFocal;
            scale = (startScale * d.scale).clamp(.5, 2.5);
            rot = startRot + d.rotation;
          }),
          onScaleEnd: (_) {
            if ((pos - goal).distance < 70 && (scale - 1.4).abs() < .2 && rot.abs() < .2) solve(p.note);
          },
          child: Stack(children: [
            Positioned(left: pos.dx, top: pos.dy, child: Transform.rotate(angle: rot, child: Transform.scale(scale: scale, child: photo(.65)))),
          ]),
        ),
      ),
      Positioned(right: 40, top: 480, child: FilledButton(onPressed: () => setState(() => matching = false), child: const Text('Batal', style: TextStyle(fontSize: 48)))),
    ];
  }
}

ColorFilter filter(double exposure, double contrast, bool negative) {
  final c = (.4 + contrast * 1.2) * (negative ? -1 : 1);
  final o = (negative ? 255.0 : 0.0) + 128 * (1 - c.abs()) * (negative ? -1 : 1) + (exposure - .5) * 160;
  return ColorFilter.matrix([c, 0, 0, 0, o, 0, c, 0, 0, o, 0, 0, c, 0, o, 0, 0, 0, 1, 0]);
}

class Dial extends StatefulWidget {
  const Dial(this.sizes, this.answer, this.initial, {super.key});
  final List<int> sizes, answer, initial;
  @override
  State<Dial> createState() => _DialState();
}

class _DialState extends State<Dial> {
  late final v = [...widget.initial];
  @override
  Widget build(BuildContext context) => AlertDialog(
        content: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < v.length; i++)
            TextButton(
              onPressed: () => setState(() => v[i] = (v[i] + (widget.sizes[i] == 60 ? 5 : 1)) % widget.sizes[i]),
              child: Text(widget.sizes[i] == 60 ? v[i].toString().padLeft(2, '0') : '${v[i]}', style: const TextStyle(fontSize: 40)),
            ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, List.generate(v.length, (i) => v[i] % widget.sizes[i] == widget.answer[i] % widget.sizes[i]).every((e) => e)),
            child: const Text('Setel'),
          ),
        ],
      );
}

class Darkroom extends StatefulWidget {
  const Darkroom(this.puzzle, {super.key});
  final Puzzle puzzle;
  @override
  State<Darkroom> createState() => _DarkroomState();
}

class _DarkroomState extends State<Darkroom> {
  double e = .5, c = .5;
  bool n = false;
  bool get ok {
    if (c < .75) return false;
    if (widget.puzzle.photo == 'foto_dapur_lama') return !n && e > .35 && e < .65;
    if (widget.puzzle.photo == 'foto_potret_hilang') return n && e < .3;
    return n;
  }

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
        backgroundColor: const Color(0xff2a0806),
        child: SafeArea(
          child: Row(children: [
            Expanded(child: Center(child: ColorFiltered(colorFilter: filter(e, c, n), child: Image.asset('assets/art/foto/${widget.puzzle.photo}.png')))),
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                const Text('Exposure'),
                Slider(value: e, onChanged: (v) => setState(() => e = v)),
                const Text('Contrast'),
                Slider(value: c, onChanged: (v) => setState(() => c = v)),
                SwitchListTile(title: const Text('Negatif'), value: n, onChanged: (v) => setState(() => n = v)),
                if (ok) Text(widget.puzzle.note, style: const TextStyle(fontSize: 22, color: Colors.cyanAccent)),
                FilledButton(onPressed: () => Navigator.pop(context, ok), child: Text(ok ? 'Simpan' : 'Kembali')),
              ]),
            ),
          ]),
        ),
      );
}

class Sorter extends StatefulWidget {
  const Sorter({super.key});
  @override
  State<Sorter> createState() => _SorterState();
}

class _SorterState extends State<Sorter> {
  final picked = <String>[];
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Urutkan memori ${picked.length}/4'),
        content: Wrap(spacing: 8, children: [
          for (final f in const ['foto_kamar', 'foto_rumah', 'foto_potret_hilang', 'foto_keluarga'])
            GestureDetector(
              onTap: () {
                if (picked.contains(f)) return;
                setState(() => picked.add(f));
                if (picked.length < 4) return;
                if (picked.join() == order.join()) {
                  Navigator.pop(context, true);
                } else {
                  setState(picked.clear);
                }
              },
              child: Opacity(opacity: picked.contains(f) ? .3 : 1, child: Image.asset('assets/art/foto/$f.png', width: 110)),
            ),
        ]),
      );
}

class Steam extends CustomPainter {
  Steam(this.t) : super(repaint: t);
  final Animation<double> t;
  @override
  void paint(Canvas canvas, Size s) {
    for (var i = 0; i < 24; i++) {
      final k = (t.value + i / 24) % 1;
      canvas.drawCircle(Offset(s.width / 2 + sin(k * 6 + i) * 60, s.height * (1 - k)), 10 + k * 28, Paint()..color = Colors.white.withAlpha((70 * (1 - k)).round()));
    }
  }

  @override
  bool shouldRepaint(Steam old) => false;
}
