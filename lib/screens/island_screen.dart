import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../art/bruno.dart';
import '../art/live_bruno.dart';
import '../art/pieces.dart';
import '../core/economy.dart';
import '../core/theme.dart';
import '../services/friends_hub.dart';
import 'package:share_plus/share_plus.dart';
import '../state/app_model.dart';
import '../state/friends.dart';
import '../widgets/island_life.dart';
import '../widgets/island_view.dart';
import 'reward_flow.dart' show NameField;

enum _Mode { none, place, move }

enum _Sheet { none, shop, style, friends }

class IslandScreen extends StatefulWidget {
  const IslandScreen({super.key});
  @override
  State<IslandScreen> createState() => _IslandScreenState();
}

class _IslandScreenState extends State<IslandScreen> {
  final _view = GlobalKey<IslandViewState>();
  _Mode mode = _Mode.none;
  _Sheet sheet = _Sheet.none;
  String tab = 'deco';
  ({String k, int? inv})? pick;
  String? selected;
  (int, int)? ghost;
  String? fresh;
  Friend? visit;
  String? nudgeNote;
  bool nudging = false;

  /// The light follows the clock: repaint every minute.
  late final Timer _clock = Timer.periodic(const Duration(minutes: 1), (_) {
    if (mounted) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final m = AppScope.read(context);
    if (m.openShopOnIsland) {
      sheet = _Sheet.shop;
      tab = 'wonders';
      WidgetsBinding.instance.addPostFrameCallback((_) => m.consumeOpenShop());
    }
  }

  void _setSheet(_Sheet s) => setState(() {
        sheet = sheet == s ? _Sheet.none : s;
        mode = _Mode.none;
        selected = null;
        ghost = null;
        pick = null;
      });

  void _cancelMode() => setState(() {
        mode = _Mode.none;
        selected = null;
        ghost = null;
        pick = null;
      });

  Future<void> _rename(AppModel m) async {
    final c = TextEditingController(text: m.islandName);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nome dell’isola', style: LF.sub22),
        content: NameField(controller: c, onChanged: () {}),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: LF.greenDark),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Salva'),
          ),
        ],
      ),
    );
    if (ok == true) m.rename(c.text);
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final fr = visit;
    final days = fr?.days ?? m.totalDays;
    final placed = fr != null ? fr.placed : m.placed;
    final st = styleById(fr?.style ?? m.style);
    final ownHidden = fr == null && m.hidden;
    final friendHidden = fr != null && fr.status == FriendStatus.hidden;
    final b = m.bruno;
    final look = SkyLook(hourNow(), st.sky);
    final ink = look.text;

    // lots to highlight
    var hl = const LotHighlight();
    var ghostOk = true;
    if (fr == null && mode == _Mode.place && pick != null) {
      final foot = catalog[pick!.k]!.foot;
      hl = LotHighlight(ok: _freeLots(m, foot, null));
    } else if (fr == null && mode == _Mode.move && selected != null) {
      final p = m.placed.firstWhere((x) => x.id == selected);
      if (ghost != null) {
        ghostOk = m.canPlace(ghost!.$1, ghost!.$2, p.f, except: p.id);
        final foot = {
          for (var a = 0; a < p.f; a++)
            for (var c = 0; c < p.f; c++) (ghost!.$1 + a) * 100 + ghost!.$2 + c
        };
        hl = ghostOk ? LotHighlight(ok: foot) : LotHighlight(bad: foot);
      } else {
        hl = LotHighlight(ok: _freeLots(m, p.f, p.id));
      }
    }

    const panelH = 296.0;
    final top = MediaQuery.paddingOf(context).top;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [look.top, look.mid, look.low],
            stops: const [0, .55, 1],
          ),
        ),
        child: Stack(children: [
          Positioned.fill(child: NightSky(night: look.night, moonTop: top + 150)),
          // the island
          Positioned.fill(
            child: Visibility(
              visible: !ownHidden,
              maintainState: true,
              child: IslandView(
                key: _view,
                days: days,
                placed: placed,
                style: st,
                insets: EdgeInsets.only(top: top + 110, bottom: panelH),
                highlight: hl,
                selectedId: selected,
                ghost: ghost,
                ghostOk: ghostOk,
                freshId: fresh,
                moveMode: fr == null && mode == _Mode.move,
                grey: fr != null && fr.stopped,
                onTapLot: fr == null ? (u, v) => _tapLot(m, u, v) : null,
                onTapPiece: (id) => setState(() {
                  selected = id;
                }),
                onDragPiece: (id, u, v) {
                  if (ghost != (u, v)) setState(() => ghost = (u, v));
                },
                onDropPiece: (id) {
                  final g = ghost;
                  setState(() => ghost = null);
                  if (g != null && m.moveTo(id, g.$1, g.$2)) setState(() => fresh = id);
                },
              ),
            ),
          ),

          if (ownHidden)
            Positioned(
              left: 24,
              right: 24,
              top: top + 170,
              child: _HiddenCard(
                title: 'Isola nascosta',
                text: '${giorni(m.idle)} senza allenamento. Niente è perso: un giorno attivo e torna com’era.',
              ),
            ),
          if (friendHidden)
            Positioned(
              left: 24,
              right: 24,
              top: top + 220,
              child: _HiddenCard(
                text: '${fr.name} non si allena da ${fr.idle} giorni. L’isola torna appena si allena: non perde niente.',
              ),
            ),

          // header with white fade
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: top + 110,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [look.header, look.header, look.header.withValues(alpha: 0)],
                    stops: const [0, .62, 1],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 8,
            right: 24,
            top: top + 12,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconButton(
                tooltip: 'Indietro',
                onPressed: () => fr != null ? setState(() => visit = null) : Navigator.maybePop(context),
                icon: Icon(Icons.arrow_back, color: ink),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (fr != null) ...[
                      Text('L’ISOLA DI ${fr.name.toUpperCase()}', style: LF.note13.copyWith(color: look.textSoft)),
                      Text(fr.isle, style: LF.title28.copyWith(fontSize: 26, color: ink)),
                    ] else
                      InkWell(
                        onTap: () => _rename(m),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(
                            child: Text(
                              m.islandName.isEmpty ? 'La tua isola' : m.islandName,
                              overflow: TextOverflow.ellipsis,
                              style: LF.title28.copyWith(fontSize: 26, color: ink),
                            ),
                          ),
                          const SizedBox(width: 8),
                          look.dark
                              ? const ColorFiltered(
                                  colorFilter: ColorFilter.mode(Color(0xFFF2F4FA), BlendMode.srcIn), child: PencilIcon())
                              : const PencilIcon(),
                        ]),
                      ),
                    const Barra(),
                  ]),
                ),
              ),
              if (fr == null)
                Container(
                  decoration: BoxDecoration(color: LF.white, border: Border.all(color: LF.ink, width: 2)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  child: Semantics(
                    label: '${m.plates} piastre',
                    excludeSemantics: true,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const CoinIcon(),
                      const SizedBox(width: 6),
                      Text('${m.plates}',
                          style: const TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
            ]),
          ),

          if (fr == null && mode != _Mode.none)
            Positioned(
              left: 16,
              right: 16,
              top: top + 104,
              child: Container(
                color: LF.ink,
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(children: [
                  Expanded(
                    child: Text(_hint(m),
                        style: const TextStyle(
                            fontFamily: LF.font, fontSize: 14, fontWeight: FontWeight.w700, height: 1.35, color: LF.white)),
                  ),
                  if (mode == _Mode.move && selected != null) ...[
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: LF.white,
                          side: const BorderSide(color: LF.white, width: 2),
                          minimumSize: const Size(44, 40)),
                      onPressed: () {
                        m.stow(selected!);
                        setState(() {
                          selected = null;
                          ghost = null;
                        });
                      },
                      child: const Text('Riponi'),
                    ),
                    const SizedBox(width: 6),
                  ],
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: LF.white, foregroundColor: LF.ink, minimumSize: const Size(44, 40)),
                    onPressed: _cancelMode,
                    child: const Text('Fine'),
                  ),
                ]),
              ),
            ),

          // zoom
          Positioned(
            right: 16,
            bottom: panelH + 16,
            child: Column(children: [
              _ZoomBtn('+', 'Avvicina', () => _view.currentState?.zoomBy(1.4)),
              const SizedBox(height: 6),
              _ZoomBtn('−', 'Allontana', () => _view.currentState?.zoomBy(1 / 1.4)),
              const SizedBox(height: 6),
              _ZoomBtn('⤢', 'Mostra tutta l’isola', () => _view.currentState?.fit()),
            ]),
          ),

          // bottom panel
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: panelH,
            child: fr == null ? _homePanel(m, b) : _visitPanel(m, fr),
          ),

          if (sheet == _Sheet.shop) _shopSheet(m),
          if (sheet == _Sheet.style) _styleSheet(m),
          if (sheet == _Sheet.friends) _friendsSheet(m),
        ]),
      ),
    );
  }

  Set<int> _freeLots(AppModel m, int foot, String? except) {
    final n = islandSide(m.totalDays), o = (gridG - n) ~/ 2;
    return {
      for (var i = o; i < o + n; i++)
        for (var j = o; j < o + n; j++)
          if (m.canPlace(i, j, foot, except: except)) i * 100 + j
    };
  }

  void _tapLot(AppModel m, int u, int v) {
    if (mode == _Mode.place && pick != null) {
      final id = m.place(pick!.k, u, v, fromInventory: pick!.inv);
      if (id != null) {
        setState(() {
          fresh = id;
          mode = _Mode.none;
          pick = null;
        });
      }
    } else if (mode == _Mode.move && selected != null) {
      if (m.moveTo(selected!, u, v)) setState(() => fresh = selected);
    }
  }

  String _hint(AppModel m) {
    if (mode == _Mode.place && pick != null) {
      final it = catalog[pick!.k]!;
      return 'Tocca un lotto giallo per ${it.name}${pick!.inv == null ? ' (${it.price} piastre)' : ''}.';
    }
    if (selected != null) {
      return ghost != null ? 'Lascia dove vuoi metterlo.' : 'Trascinalo, o tocca un lotto giallo. Riponi lo mette in magazzino.';
    }
    return 'Tocca o trascina un pezzo.';
  }

  Widget _panel({required List<Widget> children}) => Container(
        decoration: const BoxDecoration(color: LF.white, border: Border(top: BorderSide(color: LF.line))),
        padding: EdgeInsets.fromLTRB(24, 14, 24, 14 + MediaQuery.paddingOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  Widget _homePanel(AppModel m, BrunoState b) {
    final s = m.streak, lvl = ladderLevel(s), next = daysToNextLevel(s);
    final d = m.totalDays;
    final nm = (d ~/ 10) * 10 + 10;
    final nc = d % 10 < 5 ? (d ~/ 10) * 10 + 5 : (d ~/ 10) * 10 + 15;
    final goal = '${nc < nm ? 'Forziere tra ${giorni(nc - d)} · ' : ''}Traguardo tra ${giorni(nm - d)}'
        '${nc > nm ? ' · forziere tra ${giorni(nc - d)}' : ''}';
    return _panel(children: [
      GestureDetector(
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text('$d',
              style: const TextStyle(
                  fontFamily: LF.font, fontSize: 40, fontWeight: FontWeight.w800, height: 1, letterSpacing: -1.2)),
          const SizedBox(width: 10),
          const Text('giorni di allenamento', style: TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w700, color: LF.grey)),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: Text('Serie di ${giorni(s)} · ×${formatMult(multiplier(s))}',
              style: const TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w700)),
        ),
        Text(next != null ? '×${formatMult(ladderMults[lvl + 1])} tra ${giorni(next)}' : 'Al massimo',
            style: LF.body15.copyWith(color: LF.grey)),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(child: SizedBox(height: 8, child: ColoredBox(color: i <= lvl ? LF.green : LF.line))),
        ],
      ]),
      const SizedBox(height: 6),
      Text(goal, style: LF.note13),
      const SizedBox(height: 10),
      Row(children: [
        LiveBruno(pose: b.pose, fade: b.fade, size: 56),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            color: LF.paper,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(b.line,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: LF.bubble.copyWith(fontSize: 14, height: 1.3)),
          ),
        ),
      ]),
      const Spacer(),
      Row(children: [
        Expanded(flex: 5, child: InkButton('Negozio', onPressed: m.hidden ? null : () => _setSheet(_Sheet.shop))),
        const SizedBox(width: 6),
        Expanded(flex: 4, child: InkOutlineButton('Stile', pad: 4, onPressed: m.hidden ? null : () => _setSheet(_Sheet.style))),
        const SizedBox(width: 6),
        Expanded(
          flex: 4,
          child: InkOutlineButton('Sposta', pad: 4,
              selected: mode == _Mode.move,
              onPressed: m.hidden
                  ? null
                  : () => setState(() {
                        sheet = _Sheet.none;
                        pick = null;
                        ghost = null;
                        selected = null;
                        mode = mode == _Mode.move ? _Mode.none : _Mode.move;
                      })),
        ),
        const SizedBox(width: 6),
        Expanded(flex: 4, child: InkOutlineButton('Amici', pad: 4, onPressed: () => _setSheet(_Sheet.friends))),
      ]),
    ]);
  }

  Future<void> _nudge(Friend fr) async {
    setState(() => nudging = true);
    final err = await FriendsHub.instance.nudge(fr);
    if (!mounted) return;
    setState(() {
      nudging = false;
      nudgeNote = err ?? 'Mandato a ${fr.name}: «Ti aspettiamo sull’isola. Una giornata attiva e torna tutto.»';
    });
  }

  Widget _visitPanel(AppModel m, Friend fr) {
    final left = FriendsHub.instance.nudgeLeft(fr);
    return _panel(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text('${fr.days}',
            style: const TextStyle(fontFamily: LF.font, fontSize: 40, fontWeight: FontWeight.w800, height: 1, letterSpacing: -1.2)),
        const SizedBox(width: 10),
        const Text('giorni di allenamento', style: TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w700, color: LF.grey)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Bruno(pose: fr.stopped ? BrunoPose.esausto : BrunoPose.felice, fade: fr.stopped ? .9 : 0, size: 56),
        const SizedBox(width: 10),
        Expanded(child: Text(fr.statusText, style: const TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w700, height: 1.4))),
      ]),
      if (nudgeNote != null) ...[
        const SizedBox(height: 8),
        Text(nudgeNote!, style: LF.note13.copyWith(color: LF.greenDark)),
      ],
      const Spacer(),
      if (fr.stopped) ...[
        InkButton(
          left > 0 ? 'Di nuovo tra ${giorni(left)}' : 'Chiedi a ${fr.name} di tornare',
          onPressed: left > 0 || nudging ? null : () => _nudge(fr),
        ),
        const SizedBox(height: 6),
      ],
      InkOutlineButton('Torna alla tua isola', onPressed: () => setState(() {
            visit = null;
            nudgeNote = null;
          })),
    ]);
  }

  Widget _sheet({required String title, required double height, required List<Widget> children}) => Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: height + MediaQuery.paddingOf(context).bottom,
        child: Material(
          color: LF.white,
          child: Container(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: LF.ink, width: 2))),
            padding: EdgeInsets.fromLTRB(18, 14, 18, 16 + MediaQuery.paddingOf(context).bottom),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(title, style: const TextStyle(fontFamily: LF.font, fontSize: 22, fontWeight: FontWeight.w800))),
                IconButton(
                  tooltip: 'Chiudi',
                  onPressed: () => _setSheet(_Sheet.none),
                  style: IconButton.styleFrom(shape: const RoundedRectangleBorder(), backgroundColor: LF.paper),
                  icon: const Icon(Icons.close),
                ),
              ]),
              const SizedBox(height: 8),
              ...children,
            ]),
          ),
        ),
      );

  Widget _shopSheet(AppModel m) {
    final tabs = [
      ('deco', 'Decorazioni'),
      ('case', 'Case'),
      ('wonders', 'Meraviglie'),
      ('inv', 'Magazzino${m.inventory.isNotEmpty ? ' ${m.inventory.length}' : ''}'),
    ];
    final note = switch (tab) {
      'deco' => 'Costano poco: con una giornata ne prendi un paio.',
      'case' => 'Una casa semplice costa una giornata.',
      'wonders' => 'Una nuova ogni 10 giorni. Si comprano con le piastre messe da parte.',
      _ => m.inventory.isNotEmpty
          ? 'Pezzi riposti o trovati nei forzieri. Metterli non costa niente.'
          : 'Vuoto. Con Sposta puoi riporre qui un pezzo senza perderlo.',
    };
    final cards = <Widget>[];
    void choose(String k, int? inv) => setState(() {
          pick = (k: k, inv: inv);
          mode = _Mode.place;
          sheet = _Sheet.none;
          selected = null;
        });
    if (tab == 'inv') {
      for (var n = 0; n < m.inventory.length; n++) {
        final k = m.inventory[n];
        cards.add(_ShopCard(k: k, name: catalog[k]!.name, price: 'Metti', priceColor: LF.greenDark, onTap: () => choose(k, n)));
      }
    } else if (tab == 'wonders') {
      for (final w in wondersForShop(m.owns)) {
        final own = m.owns(w.key), open = m.totalDays >= w.fromDay;
        final can = canBuy(item: w, plates: m.plates, day: m.totalDays, owned: own);
        cards.add(_ShopCard(
          k: w.key,
          name: w.name,
          price: own ? 'È tua' : open ? '${w.price} piastre' : 'Dal giorno ${w.fromDay}',
          priceColor: own ? LF.greenDark : LF.ink,
          highlight: can,
          dim: !(can || own),
          onTap: can ? () => choose(w.key, null) : null,
        ));
      }
    } else {
      for (final it in tab == 'deco' ? decorations : houses) {
        final can = m.plates >= it.price;
        cards.add(_ShopCard(
          k: it.key,
          name: it.name,
          price: '${it.price} piastre',
          dim: !can,
          onTap: can ? () => choose(it.key, null) : null,
        ));
      }
    }
    return _sheet(title: 'Negozio', height: 460, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final (id, n) in tabs) ...[
            InkOutlineButton(n, height: 38, pad: 7, size: 13, selected: tab == id, onPressed: () => setState(() => tab = id)),
            const SizedBox(width: 4),
          ],
        ]),
      ),
      const SizedBox(height: 8),
      Text(note, style: LF.note13),
      const SizedBox(height: 8),
      Expanded(
        child: GridView.count(
          crossAxisCount: 4,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: .62,
          children: cards,
        ),
      ),
    ]);
  }

  Widget _styleSheet(AppModel m) => _sheet(title: 'Stile dell’isola', height: 360, children: [
        const Text('Cambia terreno e strade, i pezzi restano. Uno stile si compra una volta e si cambia quando vuoi.',
            style: LF.note13),
        const SizedBox(height: 12),
        GridView.count(
          shrinkWrap: true,
          crossAxisCount: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.6,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final s in islandStyles)
              Builder(builder: (_) {
                final own = m.ownStyles.contains(s.id), on = m.style == s.id, can = own || m.plates >= s.price;
                return Opacity(
                  opacity: can ? 1 : .45,
                  child: Material(
                    color: LF.white,
                    shape: RoundedRectangleBorder(side: BorderSide(color: on ? LF.green : LF.line, width: 2)),
                    child: InkWell(
                      onTap: can && !on ? () => m.useStyle(s.id) : null,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(children: [
                          CustomPaint(size: const Size(44, 34), painter: _SwatchPainter(s)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(s.name, style: const TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w800)),
                              Text(on ? 'In uso' : own ? 'Tuo, usalo' : '${s.price} piastre', style: LF.note13),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ]);

  /// The name friends see, asked once.
  Future<bool> _askName(AppModel m) async {
    if (m.personName.isNotEmpty) return true;
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Come ti chiami?', style: LF.sub22),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Lo vedono solo i tuoi amici, accanto alla tua isola.', style: LF.note13),
          const SizedBox(height: 12),
          TextField(controller: c, autofocus: true, maxLength: 20, textCapitalization: TextCapitalization.words),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continua')),
        ],
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return false;
    m.setPersonName(c.text);
    return true;
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _invite(AppModel m) async {
    if (!await _askName(m)) return;
    final hub = FriendsHub.instance;
    final code = await hub.myCode();
    if (!mounted) return;
    if (code == null) return _say('Serve la connessione a internet.');
    await SharePlus.instance.share(ShareParams(text: hub.inviteText(code)));
  }

  Future<void> _addByCode(AppModel m) async {
    if (!await _askName(m)) return;
    if (!mounted) return;
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Codice di un amico', style: LF.sub22),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 7,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'ABC234', counterText: ''),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annulla')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Aggiungi')),
        ],
      ),
    );
    if (code == null) return;
    final err = await FriendsHub.instance.add(code);
    if (!mounted) return;
    _say(err ?? 'Aggiunto. La sua isola è nella lista.');
  }

  Future<void> _manage(Friend f, String action) async {
    final block = action == 'block';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(block ? 'Bloccare ${f.name}?' : 'Togliere ${f.name}?', style: LF.sub22),
        content: Text(
            block
                ? 'Sparisce dalla lista e non può più aggiungerti con il tuo codice. Non riceve nessun avviso.'
                : 'Sparisce dalla lista, e tu dalla sua. Potete aggiungervi di nuovo con il codice.',
            style: LF.body15),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(block ? 'Blocca' : 'Togli')),
        ],
      ),
    );
    if (ok != true) return;
    final done = await FriendsHub.instance.remove(f, block: block);
    if (mounted && !done) _say('Non riuscito. Riprova tra poco.');
  }

  Widget _friendsSheet(AppModel m) => ListenableBuilder(
        listenable: FriendsHub.instance,
        builder: (context, _) {
          final list = FriendsHub.instance.friends;
          return _sheet(title: 'Amici', height: 440, children: [
            const Text('Nessuna classifica. Passi a trovarli, e a chi si è fermato puoi chiedere di tornare.', style: LF.note13),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: InkButton('Invita', height: 44, onPressed: () => _invite(m))),
              const SizedBox(width: 8),
              Expanded(child: InkOutlineButton('Ho un codice', height: 44, onPressed: () => _addByCode(m))),
            ]),
            if (m.inviteCode.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Il tuo codice: ${m.inviteCode}', style: LF.note13.copyWith(color: LF.ink)),
            ],
            const SizedBox(height: 12),
            const Divider(height: 2, thickness: 2, color: LF.ink),
            Expanded(
                child: ListView(padding: EdgeInsets.zero, children: [
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Text('Ancora nessuno. Manda il tuo codice: chi lo inserisce compare qui, e tu da lui.',
                    style: LF.body15),
              ),
            for (final f in list)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: LF.line))),
                child: Row(children: [
                  Bruno(
                      pose: f.stopped ? BrunoPose.esausto : BrunoPose.felice,
                      fade: f.status == FriendStatus.idle ? .6 : f.stopped ? .9 : 0,
                      size: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(f.title, style: const TextStyle(fontFamily: LF.font, fontSize: 16, fontWeight: FontWeight.w800)),
                      Text(f.line, style: LF.note13),
                    ]),
                  ),
                  InkOutlineButton('Visita', height: 40, onPressed: () => setState(() {
                        visit = f;
                        nudgeNote = null;
                        sheet = _Sheet.none;
                        mode = _Mode.none;
                        selected = null;
                      })),
                  PopupMenuButton<String>(
                    tooltip: 'Altro',
                    onSelected: (a) => _manage(f, a),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'remove', child: Text('Togli dagli amici')),
                      PopupMenuItem(value: 'block', child: Text('Blocca')),
                    ],
                  ),
                ]),
              ),
                ]),
            ),
          ]);
        },
      );
}

class _ShopCard extends StatelessWidget {
  const _ShopCard({
    required this.k,
    required this.name,
    required this.price,
    this.priceColor = LF.ink,
    this.highlight = false,
    this.dim = false,
    this.onTap,
  });
  final String k, name, price;
  final Color priceColor;
  final bool highlight, dim;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: dim ? .45 : 1,
        child: Material(
          color: highlight ? LF.mint : LF.white,
          shape: RoundedRectangleBorder(side: BorderSide(color: highlight ? LF.green : LF.line, width: 2)),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Column(children: [
                PieceThumb(k, box: 52),
                const SizedBox(height: 4),
                Expanded(
                  child: Text(name,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      style: const TextStyle(fontFamily: LF.font, fontSize: 12, fontWeight: FontWeight.w700, height: 1.2)),
                ),
                Text(price,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: LF.font, fontSize: 12, fontWeight: FontWeight.w800, color: priceColor)),
              ]),
            ),
          ),
        ),
      );
}

class _ZoomBtn extends StatelessWidget {
  const _ZoomBtn(this.label, this.tip, this.onTap);
  final String label, tip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: Material(
          color: LF.ink,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Text(label,
                    style: const TextStyle(fontFamily: LF.font, fontSize: 22, fontWeight: FontWeight.w700, color: LF.white)),
              ),
            ),
          ),
        ),
      );
}

class _HiddenCard extends StatelessWidget {
  const _HiddenCard({this.title, required this.text});
  final String? title;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: LF.white, border: Border.all(color: LF.ink, width: 2)),
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const Bruno(pose: BrunoPose.esausto, fade: .9, size: 72),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) Text(title!, style: LF.sub22.copyWith(fontWeight: FontWeight.w800)),
              Text(text, style: const TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w700, height: 1.4)),
            ]),
          ),
        ]),
      );
}

class _SwatchPainter extends CustomPainter {
  _SwatchPainter(this.s);
  final IslandStyle s;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    void poly(List<double> pts, int c) {
      final path = Path()..moveTo(pts[0], pts[1]);
      for (var i = 2; i < pts.length; i += 2) {
        path.lineTo(pts[i], pts[i + 1]);
      }
      canvas.drawPath(path..close(), p..color = Color(c));
    }

    poly([22, 2, 42, 12, 22, 22, 2, 12], s.land[0]);
    poly([22, 10, 30, 14, 22, 18, 14, 14], s.road[0]);
    poly([2, 12, 22, 22, 22, 32, 2, 22], s.edge[0]);
    poly([22, 22, 42, 12, 42, 22, 22, 32], s.edge[1]);
  }

  @override
  bool shouldRepaint(_SwatchPainter old) => old.s != s;
}
