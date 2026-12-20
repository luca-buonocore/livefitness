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

/// [hour] with minutes as a fraction (16.5 is 16:30).
Color sceneColor(Mood mood, double hour) => switch (mood) {
      Mood.festa || Mood.ritorno || Mood.carica => sceneGreen,
      Mood.attesa => hour < 16
          ? sceneGreen
          : hour < 17
              ? Color.lerp(sceneGreen, sceneLime, hour - 16)!
              : Color.lerp(sceneLime, sceneYellow, ((hour - 17) / 3).clamp(0.0, 1.0))!,
      Mood.promemoria => sceneYellow,
      Mood.ieri || Mood.congelato => sceneOrange,
      Mood.dramma || Mood.nascosta => sceneRed,
    };

/// Seconds for one turn of the rays; 0 means still. The screen has the
/// energy of the day: fast at the party, slow in the morning, still from
/// the yellow on.
double raysTurn(Mood mood, double hour) => switch (mood) {
      Mood.festa || Mood.ritorno => 12,
      Mood.carica => 40,
      Mood.attesa => hour < 17 ? 40 : 0,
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
