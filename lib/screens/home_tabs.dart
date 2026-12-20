import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../art/tab_icons.dart';
import '../core/theme.dart';
import 'friends_screen.dart';
import 'island_screen.dart';
import 'today.dart';

/// The three tabs: Oggi, Isola, Amici. Settings stay behind the gear on Oggi.
class HomeTabs extends StatefulWidget {
  const HomeTabs({super.key});

  /// The open tab; set it to switch (the island link, the end of a reward).
  static final current = ValueNotifier<int>(0);

  static void go(BuildContext context, int tab) => current.value = tab;

  @override
  State<HomeTabs> createState() => _HomeTabsState();
}

class _HomeTabsState extends State<HomeTabs> {
  int get tab => HomeTabs.current.value;
  final _seen = <int>{0};

  void go(int t) => HomeTabs.current.value = t;

  void _changed() => setState(() => _seen.add(tab));

  @override
  void initState() {
    super.initState();
    _seen.add(tab);
    HomeTabs.current.addListener(_changed);
  }

  @override
  void dispose() {
    HomeTabs.current.removeListener(_changed);
    super.dispose();
  }

  static const _labels = ['Oggi', 'Isola', 'Amici'];

  @override
  Widget build(BuildContext context) {
    // a tab is built the first time it is opened, then kept
    final pages = [
      const TodayScreen(),
      _seen.contains(1) ? const IslandScreen(inTab: true) : const SizedBox(),
      _seen.contains(2) ? const FriendsScreen() : const SizedBox(),
    ];
    return Scaffold(
      body: IndexedStack(index: tab, children: pages),
      bottomNavigationBar: _TabBar(tab: tab, labels: _labels, onTap: go),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.tab, required this.labels, required this.onTap});
  final int tab;
  final List<String> labels;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final icons = tabIconSets[tabIconSet]!;
    return Container(
      decoration: const BoxDecoration(
        color: LF.white,
        border: Border(top: BorderSide(color: LF.line, width: 2)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == tab,
                  label: labels[i],
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () => onTap(i),
                    child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                      if (i == tab)
                        const Positioned(top: -2, child: SizedBox(width: 48, height: 6, child: ColoredBox(color: LF.green))),
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          SvgPicture.string(_paint(icons[i], i == tab), width: 26, height: 26),
                          const SizedBox(height: 3),
                          Text(labels[i],
                              style: TextStyle(
                                  fontFamily: LF.font,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: i == tab ? LF.ink : const Color(0xFF8A8A8A))),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  static String _paint(String svg, bool on) => svg
      .replaceAll('{{m}}', on ? '#0E0E0E' : '#B8B8B8')
      .replaceAll('{{a}}', on ? '#34D67F' : '#E2E2E2')
      .replaceAll('{{w}}', '#FFFFFF');
}
