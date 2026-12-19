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
    (v) => '${v.days} GIORNI DI ALLENAMENTO! Sono fierissimo di te!',
    (v) => 'Giornata fatta! Ballo sull’isola fino a mezzanotte!',
    (v) => 'Ce l’hai fatta! Il giorno ${v.days} è nostro!',
    (v) => 'Sì, sì, SÌ! Altro pezzo per l’isola!',
    (v) => '${v.days}! Lo scrivo sulla sabbia così lo vedono tutti!',
    (v) => 'Che giornata! Mi sono emozionato, scusa!',
    (v) => 'Fatto anche oggi! Sei una macchina, lo dico a tutti!',
    (v) => 'Giorno ${v.days} in cassaforte! Domani rifacciamo festa?',
  ],
  Mood.carica: [
    (v) => 'Nuovo giorno! Il ${v.next} ci aspetta, andiamo a prenderlo!',
    (v) => 'Buongiorno! Oggi si costruisce, sento già il profumo di piastre!',
    (v) => 'Sveglia! L’isola ha fame di un pezzo nuovo!',
    (v) => 'Giorno ${v.next} in arrivo! Io sono pronto, e tu?',
    (v) => 'Che bella mattina per fare due passi! Anzi, settemila!',
    (v) => 'Oggi è il giorno buono! Lo sento nei manici!',
    (v) => 'Pronti, partenza... ${v.next}! Andiamo!',
    (v) => 'Ho già lucidato l’isola! Manchi solo tu!',
  ],
  Mood.attesa: [
    (v) => 'Ancora ${v.missing} passi e la giornata è nostra!',
    (v) => 'Mancano ${v.missing} passi! Una passeggiata e festeggiamo!',
    (v) => 'Siamo sulla buona strada! Ancora ${v.missing} passi!',
    (v) => 'Ti aspetto all’arrivo! Mancano ${v.missing} passi!',
    (v) => 'Un giro in palestra o due passi? Basta una delle due!',
    (v) => 'Io tengo il conto, tu cammina! Ancora ${v.missing}!',
    (v) => 'Quasi! Ancora ${v.missing} passi e tiro fuori i coriandoli!',
    (v) => 'L’isola aspetta il pezzo di oggi! Ancora ${v.missing} passi!',
  ],
  Mood.promemoria: [
    (v) => 'Mancano ${v.missing} passi e l’isola aspetta il pezzo di oggi! Non lasciarmi solo!',
    (v) => 'È sera e mancano ${v.missing} passi! Facciamo un giro?',
    (v) => 'Ehi! La giornata scappa! Ancora ${v.missing} passi!',
    (v) => 'Io non dormo finché non arrivano ${v.missing} passi!',
    (v) => 'Ultima chiamata! ${v.missing} passi e salviamo la giornata!',
    (v) => 'Ti prego, una passeggiata! Mancano ${v.missing} passi!',
    (v) => 'Il sole è andato, io no! Ancora ${v.missing} passi!',
    (v) => 'Non farmi diventare giallo! Mancano ${v.missing} passi!',
  ],
  Mood.ieri: [
    (v) => 'Ieri niente allenamento. Ci sono rimasto male. Oggi si recupera, vero?',
    (v) => 'Ieri ti ho aspettato tutto il giorno! Oggi però ci sei, vero?',
    (v) => 'Ho perso un po’ di colore ieri! Me lo ridai oggi?',
    (v) => 'Ieri l’isola era triste! Oggi la rimettiamo in piedi!',
    (v) => 'Un giorno saltato capita! Due no, eh!',
    (v) => 'Ieri silenzio! Oggi voglio sentire i tuoi passi!',
    (v) => 'Mi sei mancato ieri! Si riparte oggi?',
    (v) => 'Ieri ho contato le nuvole. Oggi contiamo i passi!',
  ],
  Mood.congelato: [
    (v) => 'Congelamento usato! L’isola è salva. Oggi però si cammina!',
    (v) => 'Ieri ci ha salvato il ghiaccio! Oggi tocca a te!',
    (v) => 'Brrr! Il congelamento ha protetto tutto! Oggi niente scuse!',
    (v) => 'La serie è salva, per un pelo! Oggi andiamo forte!',
    (v) => 'Ghiaccio usato, isola intatta! Adesso si muove qualcuno?',
    (v) => 'Ieri ti ho coperto io! Oggi coprimi tu!',
    (v) => 'Salvi! Ma il ghiaccio non cresce sugli alberi, eh!',
    (v) => 'Tutto a posto grazie al congelamento! Oggi si costruisce!',
  ],
  Mood.dramma: [
    (v) => '${_giorni(v.idle)} senza allenamento. Sono sfinito. Torna, ti prego!',
    (v) => 'Sono ${_giorni(v.idle)} che ti aspetto! Non ho più forze!',
    (v) => 'L’isola mi chiede di te ogni giorno! Cosa le dico?',
    (v) => 'Sto diventando rosso! Basta una passeggiata per salvarmi!',
    (v) => 'Ho smesso di contare le nuvole. Mi manchi e basta!',
    (v) => '${_giorni(v.idle)} di silenzio! Torna, anche solo per settemila passi!',
    (v) => 'Ti aspetto sulla spiaggia! Sono stanchissimo!',
    (v) => 'Le case dell’isola hanno spento le luci! Riaccendile tu!',
  ],
  Mood.nascosta: [
    (v) => 'Non vedo più l’isola. Sono sfinito. Torna, ti prego!',
    (v) => 'L’isola si è nascosta nella nebbia! Torna e la ritroviamo!',
    (v) => 'È tutto lì, te lo giuro! Basta una giornata per rivederla!',
    (v) => 'Non ho perso niente, ho solo perso te! Torna!',
    (v) => 'Ho le braccia stanche a forza di salutare! Dove sei?',
    (v) => 'L’isola dorme. Svegliala tu con una giornata!',
    (v) => 'Ti aspetto qui! Una giornata e torna tutto!',
    (v) => 'Sono senza forze! Un giro a piedi e mi rimetto in piedi!',
  ],
};

/// Bruno's line for [mood] on [day] (any running day number).
String brunoLine(Mood mood, int day, BrunoVars v) {
  if (mood == Mood.festa && v.wonder != null) {
    return 'GIORNO ${v.days}! In negozio c’è ${v.wonder}, corri a vederla!';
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
