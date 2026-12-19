# LiveFitness (simulatore)

App Flutter per iOS e Android che simula LiveFitness. Si usa come l'app vera, ma i sensori sono finti: passi, palestra e bici si simulano dal pannello di debug.

![Oggi](docs/screenshots/06-oggi-giorno9.png)

## Avvio

```bash
flutter pub get
flutter run              # emulatore iOS/Android
flutter run -d chrome    # web, per una prova veloce
flutter test             # test dell'economia e del modello
```

## Pannello di debug

Si apre con una **pressione lunga sul titolo "Oggi"**. Dall'isola funziona anche una pressione lunga sul numero di giorni.

| Comando | Cosa fa |
|---|---|
| +1.000 / +3.000 passi | Aggiunge passi. La giornata conta oltre i 5.000. |
| Palestra 40 min, Bici 20 min | Basta una delle tre per chiudere la giornata. |
| Mattina, Pomeriggio, Ore 20 | Cambia l'ora. Alle 20 parte il promemoria. |
| Giorno dopo | Chiude la giornata e passa alla successiva. |
| Salta un giorno | Chiude una giornata vuota. Usa un congelamento se ce n'è uno. |
| Giorno 0 / 9 / 14 / 99 | Preset pronti, presi dal prototipo. |
| Riduci movimento | Toglie le animazioni e mostra subito lo stato finale. |
| Ricomincia da capo | Riparte dall'onboarding. |

Lo stato è salvato sul telefono con `shared_preferences`, nella chiave `livefitness.state.v1`.

## Struttura

```
lib/
  core/economy.dart     logica pura: giornata attiva, moltiplicatore, piastre, bonus,
                        forzieri (seed fisso per giorno), negozio, geometria dell'isola
  core/theme.dart       brand: Manrope, raggio 0, la barra, colori
  state/app_model.dart  tutto lo stato in un unico ChangeNotifier, con salvataggio
  state/friends.dart    amici simulati e le loro isole
  art/                  SVG del prototipo (Bruno, pezzi, forziere) e cambio colore di Bruno
  widgets/island_view.dart  isola isometrica: zoom, pan, piazza, sposta
  screens/              onboarding, Oggi, flusso ricompense, isola (negozio, stile,
                        sposta, magazzino, amici, visita), pannello debug
test/
  economy_test.dart     regole economiche (RNG identico al prototipo JS)
  model_test.dart       flusso ricompense, salti, congelamenti, salvataggio, sposta, sollecito
```

## Note

- La giornata conta con **più di 5.000 passi**, oppure 40 minuti in palestra, oppure 20 minuti di bici sopra i 12 km/h.
- L'unico permesso obbligatorio è la posizione "Sempre". Movimento e fitness è facoltativo. L'onboarding ha due schermate e non chiede il widget, così "Più tardi" compare solo nella schermata del nome dell'isola.
- Il flusso delle ricompense copre tutta l'app: la schermata sotto non riceve tocchi né focus.
- In `docs/screenshots` ci sono le schermate principali, catturate dalla build web.
