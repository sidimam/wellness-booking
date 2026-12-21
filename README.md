# Wellness Booking

App per iPhone e iPad (SwiftUI, iOS 17+) con companion Apple Watch che prenota da sola le lezioni di un centro
Technogym **mywellness** (es. Wellness Town, Roma) all'apertura delle prenotazioni e, se la classe è
piena, tiene un **osservazione** che prende al volo i posti che si liberano.

## Novità 1.3 (build 42, 21 dicembre 2026)

- **DISDICI nella scheda della lezione**, come nell'app Technogym: una lezione prenotata (dal gateway o da mywellness) ha
  in basso il pulsante rosso DISDICI, con la conferma; se è di una ricorrenza si può disdire solo questa lezione o anche
  fermare la ricorrenza. In Prenotazioni si tocca una lezione per aprirne la scheda; restano lo scorrimento a sinistra
  (pulsante ora rosso) e la pressione lunga con «Disdici». La disdetta usa il profilo della lezione anche nell'elenco
  con più profili (prima partiva con il profilo selezionato).

Dalla build 41 (19 dicembre 2026):

- **Altro come le Impostazioni di iOS.** Su iPhone un elenco di argomenti con le icone colorate: in cima la scheda con
  l'utente e il server di casa (come l'account Apple), poi gli argomenti del gateway (Il mio profilo, Persone del centro,
  Profili, Scheduler e osservazione, Vacanze e sospensioni, Sicurezza), poi l'app (Notifiche, Aspetto, Lingua, iCloud),
  poi Registro attività e Informazioni; ogni argomento apre la sua pagina e da lì si scende ancora (Server di casa ›
  Header). Su iPad due colonne come le Impostazioni di iPad: argomenti a sinistra, pagina a destra, che scende di livello
  nella colonna di destra.
- **App iPad vera.** Fino alla build 40 l'app era solo per iPhone e sull'iPad girava in una finestra da iPhone; ora è
  un'app iPad (anche il widget): tutto schermo, anche in orizzontale e nelle finestre di iPadOS. In una finestra stretta
  «Altro» torna all'elenco come su iPhone.

Dalla build 40 (16 dicembre 2026):

- **Campanella più visibile**: bordino bianco e un filo d'ombra, verde e arancione più scuri, così si legge sul vetro
  chiaro della barra con ogni colore dell'app (come nella web UI del gateway 0.2.28).

Dalla build 39 (16 dicembre 2026):

- **Campanella verde quando è tutto a posto** (prima era blu), arancione con avvisi, rossa con errori: la stessa scala di
  colori della web UI del gateway 0.2.27.

Dalla build 38 (16 dicembre 2026):

- **Vacanze e sospensioni dell'abbonamento** (gateway 0.2.26). Altro › Vacanze e sospensioni (o il link in fondo a Centro):
  segni i giorni in cui sei in vacanza o hai sospeso l'abbonamento (un giorno o un periodo, una nota, per chi), e in quei
  giorni il gateway non prenota le tue lezioni; le lezioni seguite restano ferme e ripartono da sole quando togli il
  periodo. Lezioni, dettaglio, Prenotazioni, Watch e widget mostrano «In vacanza» (blu) o «Abbonamento sospeso»
  (arancione) invece di «Centro chiuso». Le lezioni già prenotate nel periodo non vengono disdette da sole: la pagina le
  elenca con «Disdici».

Dalla build 37 (14 dicembre 2026):

- **Lezioni senza scatti quando compaiono i filtri.** Mentre la barra scende si ridisegna solo lei, non tutta la pagina;
  date, giorni e orari sono tenuti in memoria invece di essere ricalcolati a ogni disegno. Con un calendario pieno
  (~400 lezioni) ogni ricalcolo della pagina è passato da ~200 ms a 6–9 ms (build Debug nel simulatore).

Dalla build 36 (14 dicembre 2026):

- **Filtri e giorni a scomparsa in Lezioni, come nell'app del centro.** In cima all'elenco stanno al loro posto; scorrendo
  verso il basso spariscono sotto la barra colorata e tirando giù ricompaiono, ovunque ci si trovi nell'elenco (da iOS 18;
  su iOS 17 restano fissi).
- **Campanella senza capsula colorata**: lo sfondo è quello della barra, cambia colore solo l'icona (blu, arancione, rosso).

Dalla build 35 (12 dicembre 2026):


- **Filtri di Lezioni come nell'app del centro.** Ogni capsula apre il suo foglio con CANCELLA e APPLICA: «Orario di
  inizio» con un cursore a due maniglie (Da 00:00 – A 23:50, a passi di 10 minuti), «Trainer» con la griglia delle foto
  dei trainer del centro, «Stanza» con le caselle. Il giorno scelto è pieno del colore dell'app, oggi ha lo sfondo grigio.
- **Accesso con Pocket ID** (gateway 0.2.25): da internet il gateway accetta solo Pocket ID (passkey) e il modulo mostra
  «Accedi con Pocket ID»; in casa e con la VPN restano utente e password. Altro › Server di casa › Pocket ID collega o
  scollega l'account.
- Watch, widget, Siri e menu dell'icona, col server di casa, mostrano lo stato del gateway invece del motore dell'iPhone.

Dalla build 34:


- **Lezioni: scelta del giorno e filtri come nell'app del centro.** In cima, fissi mentre l'elenco scorre, il pulsante dei
  filtri (con il numero di quelli attivi) e tre menu: «Orario di inizio» (mattina, pomeriggio, sera), «Trainer» e «Stanza».
  Sotto, la striscia dei giorni (SAB 12, DOM 13…): i giorni senza lezioni con i filtri scelti sono in grigio, un pallino
  segna le lezioni che segui (viola se il centro è chiuso). L'elenco mostra solo il giorno scelto; se resta vuoto c'è
  «Azzera filtri», e dopo una ricerca la vista passa al primo giorno successivo con risultati.
- «Solo prenotabili online» è passato dalla barra al pannello dei filtri. La selezione multipla vale anche fra giorni diversi.

Dalla build 33:

- **Persone: la spiegazione dei dati dietro l'icona (i)**, come nella web UI del gateway (0.2.24): sotto «Compagni di
  corso» non c'è più il testo fisso. La (i) a destra del titolo apre un riquadro che spiega da dove vengono i dati
  (iscritti delle lezioni che segui o hai prenotato, solo il profilo pubblico, tutto in `people.db` sul gateway) e che in
  cima c'è chi hai incontrato più spesso.

Dalla build 32:

- **Campanella dello stato del registro** in alto nelle quattro schede, come nella web UI del gateway (0.2.24): blu se non
  ci sono avvisi né errori, arancione con avvisi, rossa con errori, con il numero delle righe arrivate dopo l'ultima volta
  che hai aperto il Registro (al più 24 ore). Toccarla apre il Registro; aprirlo la riporta al blu. Con il server di casa
  conta il registro del gateway, senza server quello dell'app.

Dalla build 31:

- **Persone senza classifica**: la classifica MOVEs non c'è più, né nell'app né nella web UI del gateway (0.2.23), perché
  mywellness la dava sempre vuota per Wellness Town. Restano i compagni di corso con la ricerca e la scheda del socio con lo
  storico delle presenze. La build 30 mostrava ancora la classifica settimanale con la (i): il gateway continua a mandarle i
  dati, quindi funziona anche se non si aggiorna.

Dalla build 29:

- **Intestazione che scorre con la pagina** (iOS 18+): la fascia colorata sale insieme al titolo grande e, a titolo chiuso,
  resta una barra compatta dello stesso colore sotto cui scorrono le schede.
- **Colore «Nero»**: intestazione scura con titoli e pulsanti verde acqua, e icona nera con il calendario verde acqua.
- **Sicurezza del gateway** (amministratori, gateway 0.2.14 o successivo): in Altro il livello e il punteggio del gateway,
  con la pagina dei controlli per area, il dettaglio e cosa fare. È la stessa card «Livello di sicurezza» della web UI.

Dalla build 28:

- **Aspetto come l'app del centro**: intestazione con la sfumatura del colore dell'app e titoli grandi bianchi, lezioni come
  schede con immagine, orario, durata e pulsante **PRENOTA**; scheda della lezione con immagine grande, partecipanti,
  istruttore, informazioni e «Massimo N partecipanti».
- **Scheda «Centro»** (con il gateway 0.2.16 o successivo): avvisi del club con le chiusure e le **festività nazionali
  italiane**. Nei giorni di chiusura il gateway non prova a prenotare: le lezioni seguite restano ferme come «Centro chiuso»
  (viola, anche su Watch e widget) e ripartono da sole se la chiusura viene tolta. Gli amministratori aggiungono chiusure
  (giorni o fascia oraria) e segnano aperta una festività.
- Dalla build 27: voci del Portachiavi solo su questo dispositivo, redirect verso il gateway non seguiti, Face ID per
  Avvia/Ferma da Siri con l'iPhone bloccato.

## Novità 1.2 (build 26, 30 novembre 2026)

- **Header verso il gateway** (Altro › Header, e nel modulo «Collega al gateway»): `CF-Access-Client-Id` e
  `CF-Access-Client-Secret` già pronti per Cloudflare Access, «+» per aggiungerne altri. Partono quelli con nome e valore,
  senza interruttore.
- **Persone del centro** (con il server di casa): classifica MOVEs settimanale e mensile, compagni di corso, scheda del socio
  con lo storico delle lezioni; partecipanti nella scheda della lezione.
- Regole del gateway con data di validità, limite settimanale e secondo tentativo («Prenoto … e alle …»); le lezioni di oggi
  restano visibili fino a mezzanotte.
- Il dettaglio di ogni build è nella pagina [Changelog](https://github.com/sidimam/wellness-booking/wiki/Changelog) della wiki
  e in `changelog.md`.

## Novità 1.1 (build 2)

- **Server di casa**: l'app si collega al container [wellness-gateway](https://github.com/sidimam/wellness-gateway) su Unraid,
  che prenota e osserva 24 ore su 24 per più profili mywellness (famiglia) e manda notifiche push APNs. L'app sceglie le lezioni,
  mostra le prenotazioni attive (anche quelle fatte dall'app/sito Technogym) e permette di disdirle; le disdette fatte su mywellness
  vengono rilevate e non riprenotate. Altro → Server di casa; senza server l'app continua a lavorare da sola in primo piano.
- Immagini delle classi, target solo iPhone + Apple Watch, accesso al gateway anche via LAN (http).

## Funzioni

- **Lezioni**: scopre tutte le lezioni del centro nei prossimi N giorni (filtro predefinito "Reformer"),
  mostra posti liberi, stato (piena / lista d'attesa / apre il …), istruttore e sala. Selezione multipla,
  aggiunta "solo queste date" oppure **ogni settimana** (stesso giorno e ora).
- **Scheduler**: prenota nell'istante di apertura comunicato dall'API per ogni lezione (`bookingOpensOn`; Wellness Town:
  Reformer 3 giorni prima, le altre 7, alle 05:00), con anticipo in ms e ritentativi ravvicinati. **Regole di apertura**
  per classe configurabili in Altro → Scheduler (testo nel nome → giorni prima + ora; `*` per tutte le altre).
- **Integrazioni iOS**: widget home e lock screen (piccolo/medio/grande/circolare/rettangolare/inline), App Intents per
  Siri/Comandi rapidi/Action Button, azioni rapide dall'icona, Password AutoFill (Password di iCloud), Background App
  Refresh/Processing best-effort, iCloud KVS, Apple Watch.
- **Osservazione**: se la classe è piena l'app entra in lista d'attesa (mywellness **non** prenota
  automaticamente dalla lista: avvisa soltanto) e interroga il calendario ogni N secondi, più fitto nelle
  ultime ore utili (la disdetta è possibile fino a 2 h prima). Appena `availablePlaces > 0` chiama `Book`
  e manda una **notifica prioritaria** (Time Sensitive, passa Focus/Non disturbare, arriva su Apple Watch).
- **Scheda lezione**: toccando una lezione si vede quando l'app prenoterà (apertura comunicata dal centro o giorni/ora
  impostati) e si attiva la prenotazione automatica singola o settimanale. PRENOTA sulla scheda fa lo stesso senza aprirla;
  Seleziona serve per aggiungerne più di una.
- **Centro** (con il gateway ≥ 0.2.16): chiusure del club e festività nazionali; in quei giorni il gateway non prenota.
- **Vacanze e sospensioni** (con il gateway ≥ 0.2.26): periodi per profilo in cui il gateway non prenota; le lezioni già
  prenotate restano e si disdicono dalla stessa pagina.
- **Limite prenotazioni attive**: default 5 (regola del centro, modificabile in Altro → Centro). Il conteggio include le
  prenotazioni fatte direttamente su mywellness (`isParticipant` dal calendario letto con il login).
- **Account**: login con le credenziali mywellness (Keychain). Centro configurabile tramite URL del widget.
- **Apple Watch**: stato delle lezioni seguite, Avvia/Ferma motore, Aggiorna (WatchConnectivity).
- **Altro** (dalla build 41 come le Impostazioni: argomenti e pagine su iPhone, due colonne su iPad): colore app + icona
  alternativa (7 colori, Icon Composer), tema chiaro/scuro, lingua, iCloud KVS (impostazioni e lezioni, non la password),
  notifiche di prova, registro attività esportabile, walkthrough.

## Limite iOS da conoscere

iOS non esegue un'app in background a un orario preciso. Per prenotare alle 05:00 in punto e far girare
il osservazione l'app deve restare **in primo piano** (tiene lo schermo acceso da sola: iPhone in carica,
app aperta). In background resta solo il *BGAppRefresh* best-effort (iOS decide quando) e un promemoria
3 minuti prima dell'apertura.

## API mywellness usate (ricavate dal bundle del widget)

| Scopo | Endpoint |
|---|---|
| Login | `POST https://core.mywellness.com/v2/enduser/authentication/login` `{username,password,keepMeLoggedIn}` → `token`, `userContext.id` |
| Centro | `GET https://core.mywellness.com/v2/enduser/facility/detail?facilityUrl=…` |
| Calendario | `GET https://calendar.mywellness.com/v2/enduser/class/Search?eventTypes=Class&facilityId=…&fromDate=YYYY-MM-DD&toDate=…` (pubblico; con Bearer popola `isParticipant`) |
| Prenota | `POST https://calendar.mywellness.com/v2/enduser/class/Book` `{partitionDate:YYYYMMDD,userId,classId,station:null}` → `result` ∈ Booked, UserAddedToWaitingList, PlaceNotAvailable, ToMuchParticipants, Failed |
| Disdici | `POST https://calendar.mywellness.com/v2/enduser/class/Unbook` |

Header su ogni chiamata: `X-MWAPPS-APPID: EC1D38D7-D359-48D0-A60C-D8C0B8FB9DF9`, `X-MWAPPS-CLIENT: enduserweb`,
`X-MWAPPS-CLIENTVERSION`, `Authorization: Bearer <token>`, query `_c=it-IT`.

## Build

```bash
xcodegen generate
xcodebuild -project WellnessBooking.xcodeproj -scheme WellnessBooking \
  -destination 'platform=iOS Simulator,name=iPhone 17' build
```

Icone: `swift scripts/make_icons.swift "$PWD"` rigenera glifo, appiconset e documenti `.icon`.

### Installazione su iPhone (sviluppo)

```bash
xcodebuild -project WellnessBooking.xcodeproj -scheme WellnessBooking \
  -destination 'platform=iOS,id=<UDID>' -allowProvisioningUpdates build
xcrun devicectl device install app --device <UDID> <path>/Wellness\ Booking.app
```

### TestFlight

```bash
scripts/release.sh
```

Archive, export (firma cloud con la sessione dell'account Xcode, `-allowProvisioningUpdates`) e upload su App Store Connect
(app id 6818849644). La chiave API ASC non ha il permesso di firma cloud: non va passata a `xcodebuild`.
Prima build caricata il 3 ottobre 2026 (1.0.0 build 1).

Struttura: `WellnessBooking/` (Core + Views iOS), `Watch/`, `Icons/*.icon`, `SupportFiles/`, `scripts/`.
