/// What Bruno says, mood by mood. Bruno speaks in "Duolingo vero": a party
/// when you train, drama when you skip. He is the only one allowed "!" and
/// he never talks about the body.
///
/// Each mood has eight lines. The line of the day walks through them with
/// a stride of 3, so the same line does not come back for eight days.
library;

import 'app_model.dart' show Mood;

class BrunoVars {
  const BrunoVars({required this.days, required this.next, required this.idle, required this.missing, this.wonder});
  final int days;
  final int next;
  final int idle;
  final String missing;

  /// Wonder unlocked today, with its article ("la Torre di piastre").
  final String? wonder;
}

typedef _Line = String Function(BrunoVars v);

String _giorni(int n) => n == 1 ? '1 giorno' : '$n giorni';

final Map<Mood, List<_Line>> _lines = {
  Mood.festa: [
    (v) => '${v.days}! Chi ti ferma più?',
    (v) => 'Fatto. Lo sapevo. Lo sapevo solo io, ma lo sapevo.',
    (v) => 'Giornata chiusa! Vado a dirlo ai gabbiani.',
    (v) => 'Altro pezzo per l’isola! Il cantiere ringrazia.',
    (v) => 'Giorno ${v.days}. Me lo scrivo sulla sabbia.',
    (v) => 'Sì! Sì! SÌ! Scusa, mi sono fatto prendere.',
    (v) => 'Anche oggi! A questo punto è un’abitudine, eh.',
    (v) => '${v.days} fatti. Domani ${v.next}? Chiedo per un amico.',
  ],
  Mood.carica: [
    (v) => 'Il ${v.next} non si fa da solo.',
    (v) => 'Buongiorno! L’isola vuole un pezzo nuovo. Io pure.',
    (v) => 'Giornata nuova, isola che aspetta. Andiamo!',
    (v) => 'Settemila passi. Detti così sembrano tanti. Non lo sono.',
    (v) => 'Passi, palestra o bici? Scegli tu, io faccio il tifo.',
    (v) => 'Sono sveglio da un’ora. Ti aspettavo.',
    (v) => 'Giorno ${v.next}. Lo vedo già.',
    (v) => 'Pronto? Io sì. Da ieri sera.',
  ],
  Mood.attesa: [
    (v) => '${v.missing} passi. Praticamente un giro dell’isolato.',
    (v) => 'Ancora ${v.missing} passi e tiro fuori i coriandoli!',
    (v) => '${v.missing} passi. Una telefonata camminando e via.',
    (v) => 'Mancano ${v.missing} passi. Li ho contati due volte.',
    (v) => 'Basta una delle tre. Anche solo ${v.missing} passi!',
    (v) => 'Io tengo il conto, tu cammina. Ancora ${v.missing}.',
    (v) => 'Quasi! ${v.missing} passi e il pezzo di oggi è tuo.',
    (v) => 'L’isola aspetta. ${v.missing} passi e arriva il pezzo nuovo!',
  ],
  Mood.promemoria: [
    (v) => 'È sera. Ti ricordo che esisto.',
    (v) => 'Mancano ${v.missing} passi. Io aspetto. Qui. Da solo.',
    (v) => 'La giornata finisce a mezzanotte. Io no. Ancora ${v.missing} passi.',
    (v) => '${v.missing} passi o niente pezzo nuovo. Decidi tu. Decidi bene.',
    (v) => 'Non voglio mettere pressione. Però mancano ${v.missing} passi.',
    (v) => 'Un giro dopo cena? Sono ${v.missing} passi, ho già fatto i conti.',
    (v) => 'Sto diventando giallo. Non è un modo di dire.',
    (v) => 'Ultima chiamata! ${v.missing} passi e la giornata è salva.',
  ],
  Mood.ieri: [
    (v) => 'Ieri niente. Non dico niente. Sto dicendo qualcosa.',
    (v) => 'Ti ho aspettato tutto ieri. Oggi vieni, vero?',
    (v) => 'Ho perso un po’ di colore. Me lo ridai oggi?',
    (v) => 'Un giorno saltato capita. Due no, eh.',
    (v) => 'Ieri silenzio. Oggi voglio sentire dei passi.',
    (v) => 'Mi sei mancato ieri. Ok, basta smancerie. Muoviamoci!',
    (v) => 'Ieri ho contato le nuvole. Erano 41. Oggi contiamo passi?',
    (v) => 'Facciamo finta che ieri non sia successo. Oggi però sì!',
  ],
  Mood.congelato: [
    (v) => 'Ieri ti ha coperto il congelamento. Oggi niente scuse!',
    (v) => 'Ieri ci ha salvato il ghiaccio. Oggi tocca a te.',
    (v) => 'Brrr! Serie salva. Non abituarti.',
    (v) => 'La serie è viva, per un pelo! Oggi niente brividi.',
    (v) => 'Ghiaccio usato, isola intatta. Adesso si muove qualcuno?',
    (v) => 'Ieri ti ho coperto io. Oggi coprimi tu.',
    (v) => 'I congelamenti non crescono sugli alberi, sai.',
    (v) => 'Le cose sono salve. Il mio umore no. Rimediamo?',
  ],
  Mood.dramma: [
    (v) => '${_giorni(v.idle)} senza allenamento. Sono sfinito. Torna, ti prego!',
    (v) => 'Sono ${_giorni(v.idle)} che ti aspetto. I gabbiani non mi credono più.',
    (v) => 'L’isola chiede di te. Le ho detto che sei in ferie. Lo sei?',
    (v) => 'Sto diventando rosso. Basta una passeggiata per salvarmi!',
    (v) => 'Ho smesso di contare le nuvole. Mi manchi e basta.',
    (v) => '${_giorni(v.idle)} di silenzio. Bastano settemila passi. Anche oggi.',
    (v) => 'Ti aspetto sulla spiaggia. Ti ho tenuto il posto all’ombra.',
    (v) => 'Le case hanno spento le luci. Le riaccendi tu?',
  ],
  Mood.nascosta: [
    (v) => 'Non vedo più l’isola. È lì, giuro. Torna e la ritroviamo.',
    (v) => 'L’isola si è nascosta nella nebbia. Una giornata e riappare.',
    (v) => 'Non ho perso niente. Ho solo perso te.',
    (v) => 'È tutto com’era. Manca solo una giornata. E manchi tu.',
    (v) => 'Ho le braccia stanche a forza di salutare. Dove sei?',
    (v) => 'L’isola dorme. Svegliala tu.',
    (v) => 'Ti aspetto qui. Una giornata e torna tutto!',
    (v) => 'Sono senza forze. Un giro a piedi e mi rimetto in sesto!',
  ],
  Mood.ritorno: [
    (v) => 'RIECCOTI! Lo sapevo. Non l’ho detto a nessuno, ma lo sapevo.',
    (v) => 'Di nuovo qui! L’isola ha riacceso tutte le luci.',
    (v) => 'Eccoti! Ti ho tenuto il posto.',
    (v) => 'Mi sei mancato. Ok, abbraccio finito. Domani si rifà!',
    (v) => 'Sapevo che ti avrei rivisto! Speravo forte, ma lo sapevo.',
    (v) => 'Torna tutto verde! Anche io!',
    (v) => 'Giorno ${v.days}. Il più bello, perché ci sei di nuovo.',
    (v) => 'Rieccoci! Il moltiplicatore riparte, e noi pure.',
  ],
};

/// Bruno's line for [mood] on [day] (any running day number).
String brunoLine(Mood mood, int day, BrunoVars v) {
  if (mood == Mood.festa && v.wonder != null) {
    return 'GIORNO ${v.days}! In negozio c’è ${v.wonder}. Vai a vederla, io ti aspetto qui.';
  }
  final list = _lines[mood]!;
  final i = ((day % list.length) * 3) % list.length;
  return list[i](v);
}

/// Lines for the drama notifications (at most two a day).
String brunoDramaPush(int idle, int slot) {
  final list = _lines[Mood.dramma]!;
  final v = BrunoVars(days: 0, next: 0, idle: idle, missing: '');
  return list[((idle * 2 + slot) * 3) % list.length](v);
}
