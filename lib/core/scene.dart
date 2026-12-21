/// The colour of the home scene. It follows Bruno: green while the day is
/// open, yellowing from 16:00, yellow at 20:00, orange after a stopped day,
/// red from the second. It drops slowly and comes back at once.
library;

import 'package:material_ui/material_ui.dart';

import '../state/app_model.dart' show Mood;

const sceneGreen = Color(0xFF0F8A4F);
const sceneLime = Color(0xFF3C9C11);
const sceneYellow = Color(0xFFAF9913);
const sceneOrange = Color(0xFFB85D14);
const sceneRed = Color(0xFFC11B15);

/// Where the day should be by [hour]: nothing at 10, all of it at 20.
double expectedProgress(double hour) => ((hour - 10) / 10).clamp(0.0, 1.0);

/// How far behind the day is, from 0 (on time or ahead) to 1 (60% of the
/// day behind or more). Steps and clock together: 3.000 steps are fine at 11,
/// late at 18.
double worryOf(double progress, double hour) =>
    ((expectedProgress(hour) - progress) / .6).clamp(0.0, 1.0);

/// [worry] from [worryOf]: in the open day the colour follows it.
Color sceneColor(Mood mood, {double worry = 0}) => switch (mood) {
      Mood.festa || Mood.ritorno || Mood.carica => sceneGreen,
      Mood.attesa => worry < .5
          ? Color.lerp(sceneGreen, sceneLime, worry * 2)!
          : Color.lerp(sceneLime, sceneYellow, (worry - .5) * 2)!,
      Mood.promemoria => sceneYellow,
      Mood.ieri || Mood.congelato => sceneOrange,
      Mood.dramma || Mood.nascosta => sceneRed,
    };

/// Seconds for one turn of the rays; 0 means still. The screen has the
/// energy of the day: fast at the party, slow in the morning, still from
/// the yellow on.
double raysTurn(Mood mood, {double worry = 0}) => switch (mood) {
      Mood.festa || Mood.ritorno => 12,
      Mood.carica => 40,
      Mood.attesa => worry < .5 ? 40 : 0,
      _ => 0,
    };

/// Text of the small tag on the ring, or null.
String? ringTag(Mood mood, {required double progress, required int minutesToMidnight}) => switch (mood) {
      Mood.festa => 'FATTA',
      Mood.ritorno => 'RIECCOTI',
      Mood.attesa when progress > 0 => '${(progress * 100).floor()}%',
      Mood.promemoria =>
        minutesToMidnight >= 60 ? '${minutesToMidnight ~/ 60} ${minutesToMidnight >= 120 ? 'ORE' : 'ORA'}' : '$minutesToMidnight MIN',
      _ => null,
    };
