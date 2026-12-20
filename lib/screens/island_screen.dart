import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../art/bruno.dart';
import '../art/pieces.dart';
import '../core/economy.dart';
import '../core/theme.dart';
import '../services/friends_hub.dart';
import '../state/app_model.dart';
import '../state/friends.dart';
import '../widgets/island_life.dart';
import '../widgets/island_view.dart';
import 'reward_flow.dart' show NameField;

enum _Mode { none, place, move }

enum _Sheet { none, style }

class IslandScreen extends StatefulWidget {
  const IslandScreen({super.key, this.inTab = false, this.visitOnly});

  /// Shown as a tab of the home: no back arrow on your own island.
  final bool inTab;

  /// Opened from Amici to visit this friend: back closes the page.
  final Friend? visitOnly;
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

  // drag from the drawer
  ({String k, int? inv})? drag;
  Offset? dragAt;
  (int, int)? dropLot;
  String? tip;
  int spent = 0, spentKey = 0;
  bool drawerOpen = true;

  /// The light follows the clock: repaint every minute.
  late final Timer _clock = Timer.periodic(const Duration(minutes: 1), (_) {
    if (mounted) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    visit = widget.visitOnly;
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
    final look = SkyLook(hourNow(), st.sky);
    final ink = look.text;

    // lots to highlight
    var hl = const LotHighlight();
    var ghostOk = true;
    ({String k, int u, int v, int f, bool ok})? drop;
    if (fr == null && drag != null) {
      final f = catalog[drag!.k]!.foot;
      final free = _freeLots(m, f, null);
      final d = dropLot;
      if (d != null) {
        final ok = m.canPlace(d.$1, d.$2, f);
        drop = (k: drag!.k, u: d.$1, v: d.$2, f: f, ok: ok);
        hl = ok
            ? LotHighlight(ok: free)
            : LotHighlight(ok: free, bad: {
                for (var a = 0; a < f; a++)
                  for (var c = 0; c < f; c++) (d.$1 + a) * 100 + d.$2 + c
              });
      } else {
        hl = LotHighlight(ok: free);
      }
    } else if (fr == null && mode == _Mode.place && pick != null) {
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

    const openH = 318.0, closedH = 76.0;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final panelH = (fr != null ? 300.0 : drawerOpen ? openH : closedH) + (fr != null ? 0 : bottomPad);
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
                drop: drop,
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
              if (widget.inTab && fr == null)
                const SizedBox(width: 16)
              else
                IconButton(
                  tooltip: 'Indietro',
                  onPressed: () => fr != null && widget.visitOnly == null
                      ? setState(() => visit = null)
                      : Navigator.maybePop(context),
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

          if (fr == null && spent > 0)
            Positioned(
              right: 24,
              top: top + 54,
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(spentKey),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 1400),
                  builder: (_, t, child) => Opacity(
                    opacity: t < .7 ? 1 : (1 - t) / .3,
                    child: Transform.translate(offset: Offset(0, 10 - 14 * t), child: child),
                  ),
                  child: Container(
                    decoration: BoxDecoration(color: LF.white, border: Border.all(color: LF.greenDark, width: 2)),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    child: Text('−$spent',
                        style: const TextStyle(
                            fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w800, color: LF.greenDark)),
                  ),
                ),
              ),
            ),

          // zoom
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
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
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            left: 0,
            right: 0,
            bottom: 0,
            height: panelH,
            child: fr == null
                ? ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: openH + bottomPad,
                      maxHeight: openH + bottomPad,
                      child: _drawer(m),
                    ),
                  )
                : _visitPanel(m, fr),
          ),

          if (sheet == _Sheet.style) _styleSheet(m),

          // the piece follows the finger until it is over the island
          if (drag != null && dragAt != null && dropLot == null)
            Positioned(
              left: dragAt!.dx - 34,
              top: dragAt!.dy - 92,
              child: IgnorePointer(child: PieceThumb(drag!.k, box: 68)),
            ),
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

  // --- the drawer: pieces you drag onto the island

  void _dragStart(AppModel m, String k, int? inv, Offset g) {
    setState(() {
      drag = (k: k, inv: inv);
      mode = _Mode.none;
      sheet = _Sheet.none;
      selected = null;
      ghost = null;
      pick = null;
      tip = null;
    });
    _dragMove(m, g);
  }

  void _dragMove(AppModel m, Offset g) {
    final d = drag;
    if (d == null) return;
    final f = catalog[d.k]!.foot;
    // the piece sits a little above the finger, so the finger does not hide it
    final lot = _view.currentState?.lotAt(g - const Offset(0, 40));
    (int, int)? at;
    if (lot != null) {
      final n = islandSide(m.totalDays), o = islandOffset(m.totalDays);
      final u = lot.$1 - (f - 1), v = lot.$2 - (f - 1);
      if (u >= o - 1 && v >= o - 1 && u + f <= o + n + 1 && v + f <= o + n + 1) at = (u, v);
    }
    setState(() {
      dragAt = g;
      dropLot = at;
    });
  }

  void _dragEnd(AppModel m) {
    final d = drag, at = dropLot;
    String? id;
    if (d != null && at != null) id = m.place(d.k, at.$1, at.$2, fromInventory: d.inv);
    setState(() {
      if (id != null) {
        fresh = id;
        if (d!.inv == null) {
          spent = catalog[d.k]!.price;
          spentKey++;
        }
        tip = null;
      } else if (d != null && at != null) {
        tip = 'Lì non ci sta. Lascialo su un lotto giallo.';
      }
      drag = null;
      dragAt = null;
      dropLot = null;
    });
  }

  void _setDrawer(bool open) {
    if (open == drawerOpen) return;
    setState(() => drawerOpen = open);
  }

  void _tapTile(String k, int? inv, String? why) => setState(() {
        if (why != null) {
          tip = why;
          return;
        }
        // without dragging: tap a yellow lot, as before
        pick = (k: k, inv: inv);
        mode = _Mode.place;
        sheet = _Sheet.none;
        selected = null;
        tip = null;
      });

  Widget _drawer(AppModel m) {
    final s = m.streak;
    final d = m.totalDays;
    final nm = (d ~/ 10) * 10 + 10;
    final nc = d % 10 < 5 ? (d ~/ 10) * 10 + 5 : (d ~/ 10) * 10 + 15;
    final next = nc < nm ? 'forziere tra ${giorni(nc - d)}' : 'traguardo tra ${giorni(nm - d)}';
    final off = m.hidden;

    final tabs = [
      ('deco', 'Decorazioni'),
      ('case', 'Case'),
      ('wonders', 'Meraviglie'),
      ('inv', 'Magazzino${m.inventory.isNotEmpty ? ' ${m.inventory.length}' : ''}'),
    ];
    final note = switch (tab) {
      'deco' => 'Trascina un pezzo sull’isola. Costano poco: con una giornata ne prendi un paio.',
      'case' => 'Trascina una casa su un lotto giallo. Una casa semplice costa una giornata.',
      'wonders' => 'Una nuova ogni 10 giorni. Trascinala sull’isola quando hai le piastre.',
      _ => m.inventory.isNotEmpty
          ? 'Pezzi riposti o trovati nei forzieri. Rimetterli non costa niente.'
          : 'Vuoto. Con Sposta puoi riporre qui un pezzo senza perderlo.',
    };

    final tiles = <Widget>[];
    void add(String k, String label, {bool coin = false, String? why, int? inv, bool hot = false}) {
      final can = why == null && !off;
      tiles.add(_DrawerTile(
        k: k,
        label: label,
        coin: coin,
        dim: !can,
        hot: hot,
        dragging: drag?.k == k && drag?.inv == inv,
        onTap: off ? null : () => _tapTile(k, inv, why),
        onDragStart: can ? (g) => _dragStart(m, k, inv, g) : null,
        onDragUpdate: (g) => _dragMove(m, g),
        onDragEnd: () => _dragEnd(m),
        onPullDown: () => _setDrawer(false),
      ));
    }

    if (tab == 'inv') {
      for (var n = 0; n < m.inventory.length; n++) {
        add(m.inventory[n], 'Gratis', inv: n);
      }
    } else if (tab == 'wonders') {
      for (final w in wondersForShop(m.owns)) {
        final own = m.owns(w.key), open = d >= w.fromDay;
        final why = own
            ? '${w.name} è già tua.'
            : !open
                ? '${w.name} arriva al giorno ${w.fromDay}.'
                : m.plates < w.price
                    ? 'Per ${w.name} mancano ${w.price - m.plates} piastre.'
                    : null;
        add(w.key, own ? 'È tua' : open ? '${w.price}' : 'G. ${w.fromDay}',
            coin: !own && open, why: why, hot: why == null);
      }
    } else {
      for (final it in tab == 'deco' ? decorations : houses) {
        add(it.key, '${it.price}',
            coin: true, why: m.plates < it.price ? 'Per ${it.name} mancano ${it.price - m.plates} piastre.' : null);
      }
    }

    return Container(
      decoration: const BoxDecoration(color: LF.white, border: Border(top: BorderSide(color: LF.ink, width: 2))),
      padding: EdgeInsets.fromLTRB(0, 0, 0, 12 + MediaQuery.paddingOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // handle: tap or pull to open and close the drawer
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _setDrawer(!drawerOpen),
          onVerticalDragEnd: (d) {
            final vy = d.primaryVelocity ?? 0;
            if (vy > 50) _setDrawer(false);
            if (vy < -50) _setDrawer(true);
          },
          child: Semantics(
            button: true,
            label: drawerOpen ? 'Chiudi il cassetto' : 'Apri il cassetto',
            excludeSemantics: true,
            child: SizedBox(
              height: 22,
              child: Center(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 40, height: 5, color: const Color(0xFFBDBDBD)),
                  const SizedBox(width: 6),
                  Icon(drawerOpen ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up,
                      size: 18, color: const Color(0xFF8A8A8A)),
                ]),
              ),
            ),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragEnd: (d) {
            final vy = d.primaryVelocity ?? 0;
            if (vy > 50) _setDrawer(false);
            if (vy < -50) _setDrawer(true);
          },
          child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${giorni(d)} di allenamento',
                    style: const TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w800)),
                Text('Serie ×${formatMult(multiplier(s))} · $next',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: LF.note13),
              ]),
            ),
            InkOutlineButton('Stile', height: 38, pad: 10, size: 13,
                selected: sheet == _Sheet.style, onPressed: off ? null : () => _setSheet(_Sheet.style)),
            const SizedBox(width: 6),
            InkOutlineButton('Sposta', height: 38, pad: 10, size: 13,
                selected: mode == _Mode.move,
                onPressed: off
                    ? null
                    : () => setState(() {
                          sheet = _Sheet.none;
                          pick = null;
                          ghost = null;
                          selected = null;
                          tip = null;
                          mode = mode == _Mode.move ? _Mode.none : _Mode.move;
                        })),
          ]),
        ),
        ),
        // closed: only the header shows, the rest fades out of sight
        IgnorePointer(
          ignoring: !drawerOpen,
          child: AnimatedOpacity(
            opacity: drawerOpen ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(children: [
                for (final (id, n) in tabs) ...[
                  _Chip(n, on: tab == id, onTap: () => setState(() {
                        tab = id;
                        tip = null;
                      })),
                  const SizedBox(width: 6),
                ],
              ]),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 104,
              child: tiles.isEmpty
                  ? const SizedBox()
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      itemCount: tiles.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => tiles[i],
                    ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                off ? 'L’isola torna con il prossimo giorno attivo. Poi si costruisce.' : tip ?? note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: LF.note13.copyWith(color: tip != null ? LF.ink : null, fontWeight: tip != null ? FontWeight.w800 : null),
              ),
            ),
            ]),
          ),
        ),
      ]),
    );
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
      if (widget.visitOnly == null)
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


}

class _Chip extends StatelessWidget {
  const _Chip(this.label, {required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? LF.ink : LF.white,
          shape: const RoundedRectangleBorder(side: BorderSide(color: LF.ink, width: 2)),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Text(label,
                  style: TextStyle(
                      fontFamily: LF.font, fontSize: 13, fontWeight: FontWeight.w800, color: on ? LF.white : LF.ink)),
            ),
          ),
        ),
      );
}

/// A piece in the drawer: drag it up onto the island, or tap it.
class _DrawerTile extends StatefulWidget {
  const _DrawerTile({
    required this.k,
    required this.label,
    required this.coin,
    required this.dim,
    required this.hot,
    required this.dragging,
    required this.onTap,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onPullDown,
  });
  final String k, label;
  final bool coin, dim, hot, dragging;
  final VoidCallback? onTap;
  final void Function(Offset global)? onDragStart;
  final void Function(Offset global) onDragUpdate;
  final VoidCallback onDragEnd;
  final VoidCallback onPullDown;

  @override
  State<_DrawerTile> createState() => _DrawerTileState();
}

class _DrawerTileState extends State<_DrawerTile> {
  // the first movement decides: up takes the piece, down closes the drawer
  bool? up;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final k = w.k, label = w.label, coin = w.coin, dim = w.dim, hot = w.hot, dragging = w.dragging;
    final edge = dragging || hot ? LF.ink : LF.line;
    final it = catalog[k]!;
    // vertical drag only: sideways the drawer still scrolls
    return Semantics(
      button: true,
      label: '${it.name}, $label${coin ? ' piastre' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: w.onTap,
        onVerticalDragStart: (_) => up = null,
        onVerticalDragUpdate: (d) {
          if (up == null) {
            if (d.delta.dy == 0) return;
            up = d.delta.dy < 0;
            if (up! && w.onDragStart != null) {
              w.onDragStart!(d.globalPosition);
            } else if (!up!) {
              w.onPullDown();
            }
            return;
          }
          if (up! && w.onDragStart != null) w.onDragUpdate(d.globalPosition);
        },
        onVerticalDragEnd: (_) {
          if (up == true && w.onDragStart != null) w.onDragEnd();
          up = null;
        },
        onVerticalDragCancel: () {
          if (up == true && w.onDragStart != null) w.onDragEnd();
          up = null;
        },
        child: Opacity(
          opacity: dim ? .4 : dragging ? .35 : 1,
          child: Container(
            width: 76,
            decoration: BoxDecoration(
              color: hot ? LF.mint : LF.white,
              border: Border.all(color: edge, width: 2),
              boxShadow: [BoxShadow(color: edge, offset: const Offset(0, 3))],
            ),
            margin: const EdgeInsets.only(bottom: 3),
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
            child: Column(children: [
              Expanded(child: Center(child: PieceThumb(k, box: 52))),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (coin) ...[const CoinIcon(size: 13), const SizedBox(width: 4)],
                Text(label,
                    style: const TextStyle(fontFamily: LF.font, fontSize: 13, fontWeight: FontWeight.w800)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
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
