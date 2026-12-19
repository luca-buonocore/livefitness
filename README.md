# LiveFitness

App Flutter per iOS e Android. Conta i giorni di allenamento con i sensori veri del telefono: passi, palestra e bici. Bruno, l'isola, le piastre e il flusso premio girano intorno a quel numero.

## Avvio

```bash
flutter pub get
flutter run          # su un telefono vero: i sensori servono
flutter test         # logica pura: economia, attività, modello
```

Su emulatore l'app parte, ma passi, posizione e attività vanno simulati dagli strumenti dell'emulatore.

## Come conta la giornata

Una giornata è attiva con una di queste tre cose, nell'ora locale, fino a mezzanotte:

| | Da dove arriva |
|---|---|
| 7.000 passi | Salute / Health Connect (anche orologio). Se Salute è negata, Piano B: il sensore passi del telefono. |
| 40 min in una palestra qualunque | Posizione "Sempre" + palestre di OpenStreetMap (Overpass), in cache. Conta la visita più lunga. |
| 20 min di bici sopra 12 km/h | Riconoscimento attività + velocità GPS, sommati su più tratti. |

La posizione non lascia mai il telefono. Il tracker scrive le letture del giorno in `SharedPreferences`; solo l'interfaccia cambia lo stato del gioco (`AppSync`).

- **Android:** servizio in primo piano (`flutter_foreground_task`, tipo `location|health`) con notifica fissa: "In palestra: 12 di 40 min". Riparte dopo il riavvio.
- **iOS:** aggiornamenti di posizione in background ("Sempre"), Live Activity in palestra.

## Notifiche

Giornata fatta · ingresso in palestra · promemoria alle 20 con i passi mancanti · Bruno in Dramma dopo almeno 2 giorni fermi, massimo 2 al giorno · traguardi e forziere.

## Struttura

```
lib/
  core/economy.dart       regole: giornata attiva, moltiplicatore, piastre, bonus, forzieri, negozio, isola
  core/activity.dart      logica pura dei sensori: palestra, bici, passi, palestre OSM
  state/app_model.dart    stato del gioco (ChangeNotifier) e salvataggio
  state/bruno_lines.dart  frasi di Bruno per umore, a rotazione giornaliera
  services/
    tracker.dart          sensori -> lettura del giorno
    background.dart       servizio Android / iOS in background
    sync.dart             letture + orologio -> stato, notifiche, widget
    permissions.dart      permessi veri del sistema
    notify.dart           notifiche locali
    health_steps.dart     Salute / Health Connect
    widget_sync.dart      widget Home e schermata di blocco
    gym_live.dart         Live Activity in palestra (iOS)
    sounds.dart           suoni e vibrazioni (rispettano il silenzioso)
  art/                    Bruno (anche animato), pezzi dell'isola, forziere
  widgets/                isola isometrica, persone, luce giorno/notte
  screens/                onboarding, Oggi, storico, flusso premio, isola
android/app/src/main/     manifest, widget (Kotlin + XML), icona di stato
ios/LiveFitnessWidget/    estensione WidgetKit: Home, blocco, Live Activity
```

## iOS: passi da fare una volta in Xcode

I file ci sono già; Xcode deve solo collegarli.

1. Apri `ios/Runner.xcworkspace`. Nel target **Runner**, in *Signing & Capabilities*, aggiungi **HealthKit**, **App Groups** (`group.com.live.livefitness`) e **Background Modes** (Location updates, Background fetch). Il file `Runner/Runner.entitlements` è già collegato.
2. *File > New > Target > Widget Extension*, nome `LiveFitnessWidget`, con "Include Live Activity". Cancella i file Swift creati da Xcode e aggiungi al target quelli di `ios/LiveFitnessWidget/` (Swift, Info.plist, entitlements). Deployment target dell'estensione: iOS 16.1.
3. Aggiungi **App Groups** anche all'estensione, con lo stesso gruppo.
4. Nel `Podfile`, dentro `post_install`, abilita i permessi usati da `permission_handler`:
   ```ruby
   target.build_configurations.each do |config|
     config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] ||= ['$(inherited)',
       'PERMISSION_LOCATION=1', 'PERMISSION_LOCATION_WHENINUSE=0',
       'PERMISSION_SENSORS=1', 'PERMISSION_NOTIFICATIONS=1']
   end
   ```

## Android

`minSdk` 26. Il widget si aggiunge dall'invito nel flusso premio (un tocco) o dal launcher. Health Connect va installato sui telefoni con Android 13 o meno.

## Firebase (amici, backup, push, statistiche, crash)

I file di configurazione **non sono nel repo** (è pubblico). Dopo il clone:

- `android/app/google-services.json`
- `ios/Runner/GoogleService-Info.plist` (in Xcode: trascinalo nel target Runner)

Server: Cloud Functions in `functions/`, regole in `firestore.rules`, pagina web (isola in sola lettura e inviti) da `lib/main_viewer.dart`. Si pubblica dal computer, una volta e a ogni modifica del server:

```bash
npm install -g firebase-tools
```

```bash
firebase login
```

```bash
cd functions && npm install && cd ..
```

```bash
flutter build web -t lib/main_viewer.dart --no-web-resources-cdn
```

```bash
firebase deploy
```

| Funzione | Cosa fa |
|---|---|
| `now` | ora del server: la giornata si chiude con questa, non con l'orologio del telefono |
| `addFriend` | aggiunge un amico con il codice, da tutte e due le parti |
| `nudge` | "Chiedi a X di tornare": una push, poi 3 giorni di blocco |
| `removeFriend` | toglie un amico; con `block` non può più aggiungerti |
| `friendBack` | quando un amico fermo da almeno 2 giorni riprende, avvisa i suoi amici |
| `claimBackup` | ripristina il backup su un telefono nuovo con il codice di ripristino |
| `deleteAccount` | cancella account e dati dal server |

Le push arrivano sempre su Android. Su iPhone servono l'account Apple Developer e la chiave APNs caricata su Firebase; senza, i solleciti si vedono all'apertura dell'app.
