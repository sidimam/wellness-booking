# Registro delle modifiche — Wellness Booking

Una voce per ogni modifica, la più recente in alto, raggruppate per giorno. Serve a ricostruire lo stato del progetto
senza rileggere le conversazioni: ogni commit aggiunge qui la sua voce (cosa, perché, dove, come è stato provato).
Le voci fino al 16/11/2026 sono ricostruite dalla storia git (messaggio del commit e hash).

## 2026-12-06
- **1.3.0 (28) su TestFlight: aspetto come l'app Technogym e scheda «Centro» con le chiusure** (commit `a45e3d7`; caricata il 6/12 alle 10:47 con `scripts/release.sh`, «Upload succeeded», profilo Store con `aps-environment` production; README «Novità 1.3» e wiki Features, Home-server e Changelog, dove mancava anche la 27, nel commit successivo. Simone: «l'app iphone/ipad deve rendere l'esperienza quanto piu simile a quella di wellness con la grafica proposta», con 8 schermate dell'app del centro; «in gateway devi integrare le chiusure del centro…», «metti le festività nazionali italiane come chiusura del centro»). Le chiusure arrivano dal gateway 0.2.16; con un gateway più vecchio la scheda Centro dice «Serve il gateway 0.2.16 o successivo» e il resto funziona come prima.
  - **Stile** (nuovo `Views/WTStyle.swift`): intestazione con la sfumatura del colore dell'app e titolo grande bianco in Lezioni, Prenotazioni, Centro e Altro (la sfumatura sta dietro alla pagina: con `toolbarBackground` visibile iOS 26+ nasconde il titolo grande; i titoli bianchi valgono solo per la pagina radice e tornano del colore di sistema nelle pagine aperte sopra). Schede arrotondate con l'immagine della lezione e il chip dell'orario, chip della durata, pulsante PRENOTA a capsula, chip colorato con lo stato delle lezioni già seguite.
  - **Lezioni**: schede al posto delle righe. PRENOTA chiede «Solo questa lezione» oppure «Ogni lunedì alle 16:30»; Seleziona resta per aggiungerne più di una. Nei giorni chiusi c'è l'avviso viola «Centro chiuso» in testa al giorno, le lezioni sono in grigio e senza PRENOTA; «Solo prenotabili online» nasconde anche quelle.
  - **Scheda della lezione**: immagine grande, partecipanti, «Con ISTRUTTORE», «Informazioni», barra in fondo «Massimo N partecipanti» con il pulsante; X bianca sopra l'immagine.
  - **Scheda Centro** (nuova `Views/CenterView.swift`, tra Prenotazioni e Altro): nome del club e «Avvisi del centro» con il riquadro della data, il motivo, l'orario (tutto il giorno o fascia), l'origine (Festività nazionale, Avviso del centro, Inserita a mano) e le lezioni ferme. Le festività oltre i 60 giorni stanno in un gruppo piegato. Gli amministratori del gateway aggiungono una chiusura con + (uno o più giorni, tutto il giorno o una fascia oraria, motivo), la tolgono scorrendo, segnano aperta una festività e la richiudono.
  - **Stato «Centro chiuso»** (`closed`, viola, icona della porta) in Prenotazioni (sezione a parte con la spiegazione), sul Watch e nel widget; non conta nel numero sulla scheda Prenotazioni.
  - **Correzione**: in modalità gateway Lezioni non riconosceva le lezioni già seguite, perché confrontava l'id locale con quello del gateway («profilo|lezione|data»). Ora `trackedItem(for:)` confronta lezione, data e profilo selezionato.
  - Note di Prenotazioni come righe trasparenti (il footer dell'elenco semplice aveva una fascia bianca a tutta larghezza); «Ogni lunedì» in minuscolo come vuole l'italiano.
  - 67 testi nuovi tradotti in en/es/fr/de (488 nel catalogo). Versione 1.3.0, build 28.
  File: `project.yml`, `Localizable.xcstrings`, `WellnessBooking/Views/WTStyle.swift` e `CenterView.swift` (nuovi), `Views/ClassesView.swift`, `ClassDetailView.swift`, `WatchListView.swift`, `ContentView.swift`, `MoreView.swift`, `Core/Models.swift`, `GatewayClient.swift` (`GWClosure`, `closures()`, `addClosure`, `deleteClosure`), `WatchModels.swift`, `BookingEngine.swift`, `BookingEngine+Server.swift`, `Watch/WatchApp.swift`, `Widget/WellnessWidget.swift`.
  Prova (simulatori iOS 27.2, build Debug contro `scripts/mockui.py` con le chiusure del gateway 0.2.16): iPhone 18 Pro, in chiaro e in scuro — Lezioni (schede, PRENOTA e scelta, giorno chiuso con l'avviso), scheda della lezione, Centro (avvisi, festività piegate, Segna aperto e Richiudi, aggiunta con fascia oraria, eliminazione), Prenotazioni con la sezione Centro chiuso, Altro con la pagina aperta sopra (titolo di nuovo scuro); iPad Pro 13: Lezioni, Centro, Prenotazioni; iPhone 18 Pro Max anche in inglese («Club», «Club notices», «1 class paused»). Watch compilato e installato ma non guardato: l'accesso al simulatore non è stato concesso. Non provato: il motivo della chiusura scritto a mano (nel simulatore il testo si può solo incollare).
- **1.2.0 (27) su TestFlight: sicurezza dell'app** (piano dell'audit `RepoCasa/docs/sicurezza/sessioni/wellness.md`, Simone: «ok parti»).
  - **Keychain solo su questo dispositivo**: le voci (credenziali mywellness, token del gateway, header, token push) passano da `AfterFirstUnlock` a `AfterFirstUnlockThisDeviceOnly`. Restano leggibili in background dopo il primo sblocco, ma non finiscono più nei backup né sul prossimo iPhone. `Keychain.migrateAccessibility()` converte all'avvio le voci delle build precedenti e lo scrive nel registro («Keychain: N voci ora valgono solo su questo dispositivo»). Conseguenza: ripristinando un backup su un iPhone nuovo bisogna rifare il collegamento al gateway.
  - **Redirect non seguiti** verso il gateway: URLSession ripeteva la richiesta verso il nuovo indirizzo con gli header di Altro › Header e il Bearer. Ora un 3xx è un errore: verso `*.cloudflareaccess.com` dà il messaggio di Cloudflare Access, altrimenti «Il server rimanda a un altro indirizzo: controlla l'indirizzo del gateway (https://…)» (nuovo testo in en/de/es/fr). Stesso schema dell'app iCloud Control.
  - **Avvia/Ferma prenotazioni da Siri, Action Button e Comandi rapidi** chiedono Face ID o il codice se l'iPhone è bloccato (`authenticationPolicy = .requiresAuthentication`).
  - Dalla 27 il gateway (0.2.15) vede la build nello User-Agent: l'indicatore di sicurezza segnala i dispositivi ancora su build precedenti.
  File: `WellnessBooking/Core/Keychain.swift`, `Core/BookingEngine.swift`, `Core/GatewayClient.swift`, `Core/AppIntentsSupport.swift`, `Localizable.xcstrings`, `project.yml` (build 27).
  Prova (simulatori iOS 27.2, build Debug contro `scripts/mockui.py`): build 26 installata e collegata al gateway finto, poi build 27 installata sopra → registro «6 voci», sessione del gateway ancora valida, al riavvio nessuna nuova conversione; sull'iPad Pro 13 convertite 3 voci di una vecchia installazione. Redirect: server di prova che risponde 302 a tutto → nessuna richiesta arriva all'indirizzo di destinazione, messaggio nuovo; con destinazione `*.cloudflareaccess.com` → messaggio di Cloudflare Access. Gateway vero: `/healthz` 200, `/api/v1/me` 401, nessun redirect. Non regressione: iPhone 18 Pro (Lezioni, scheda lezione, Prenotazioni, Altro, Persone del centro, walkthrough da installazione nuova fino a «Server di casa» con le righe Cloudflare), iPhone 18 Pro Max con Apple Watch Series 12 46 mm abbinato (la lezione arriva sul Watch), iPad Pro 13 (Lezioni). Non provato: il blocco degli intent da iPhone bloccato (nel simulatore non c'è un codice) e la migrazione su un iPhone vero.

## 2026-11-30
- **README**: nuova sezione «Novità 1.2 (build 26)» (Header, Persone del centro, regole del gateway) sopra quella della 1.1,
  che era rimasta l'ultima. Richiesta «doc aggiornata? repo git wiki?». Solo documentazione. Nello stesso giro, nella wiki:
  banner 1.2 e voce «Headers» in `Features.md`.
- **1.2.0 (26) su TestFlight** (Simone: «Sì, rilascia»): pagina Header (commit `89dbd84` e `fb4c64e`) più una correzione trovata nei test di non regressione. Nel walkthrough il modulo del server sta in un riquadro alto 260 punti e le righe in fondo nascono solo scorrendo: il caricamento degli header era legato all'apparire del pulsante «Collega al gateway», fuori vista, quindi su un'installazione nuova le due righe di Cloudflare non comparivano e un gateway dietro Access non si poteva collegare dal walkthrough. Ora gli header si caricano dal primo campo (indirizzo), sempre visibile, una volta sola; riquadro del walkthrough alzato a 340 punti. Build 26 in `project.yml`.
  File: `project.yml`, `WellnessBooking/Views/ServerViews.swift`, `WellnessBooking/Views/WalkthroughView.swift`.
  Prova (simulatori iOS 27.2, build Debug contro `scripts/mockui.py`, installazione da zero): iPhone 18 Pro Max — walkthrough (pagina Server con le due righe CF, «Aggiungi header», spiegazione e «Collega al gateway»), Lezioni, scheda lezione con partecipanti, Prenotazioni, Altro (riga «Header · Nessuno»), Persone del centro, pagina Header; Apple Watch Series 12 46 mm abbinato: elenco con la lezione arrivata dall'iPhone; iPad Pro 13 (app iPhone in finestra): walkthrough Server, Lezioni, Altro. Il messaggio «Non è stato possibile leggere i dati perché non sono presenti» nel walkthrough e in Prenotazioni compare anche con il codice della build 25 (`9abfe98`, compilato a parte e provato nello stesso modo): viene dal gateway finto, non da questa versione.
- **Header senza interruttore** (Simone: «l'interruttore non ha senso, se sono configurati gli headers li deve usare altrimenti no»). Tolto «Connessione tramite Cloudflare Access» dalla pagina Header e dal modulo di collegamento: partono tutti gli header con nome valido e valore, quelli vuoti no. La pagina mostra subito le righe (le due di Cloudflare già pronte, «+» in alto sempre visibile); il modulo di collegamento ha le righe sotto la password con una riga di spiegazione; la riga in Altro dice «Nessuno» o «N attivi». Il messaggio «Bloccato da Cloudflare Access» rimanda ad Altro › Header invece che all'interruttore. Chiave `gw.headers-on` non più usata (esisteva solo nella versione di prova del commit `89dbd84`, mai su TestFlight).
  File: `Core/BookingEngine+Server.swift` (`saveGatewayHeaders(_:)` senza `on`, tolto `gatewayHeadersOn`), `Views/ServerViews.swift`, `Core/GatewayClient.swift`, `Localizable.xcstrings` (2 testi nuovi in en/es/fr/de, 4 tolti).
  Prova: build Debug riuscita; nel simulatore con gateway finto e proxy che registra gli header. Avvio con i tre header salvati dalla prova di prima (e la vecchia chiave dell'interruttore spento rimasta nel Keychain) → tutti e tre partono dal login in poi; riga `X-Prova-Header` tolta scorrendo a sinistra (Elimina), valori di Client Id e Secret svuotati, Salva → parte solo `Authorization`, riepilogo «Nessuno»; modulo di collegamento dopo Scollega: righe visibili senza interruttore. Non provato: il passaggio dalle chiavi delle build fino alla 25 (Keychain del simulatore non scrivibile da fuori). Nel simulatore alcune richieste restano ferme fino a 20–60 s dopo il login: la sessione ha `waitsForConnectivity = true` (impostazione già esistente, non toccata). Ancora non su TestFlight.
- **Header personalizzati verso il gateway, con Cloudflare Access già pronto** (Simone: «cloudflare access in headers con tastino + icona per aggiungere gli headers che mi servono. metti i 2 headers predefiniti CF-Access-Client-Id e CF-Access-Client-Secret»). Altro › Server di casa: la riga «Cloudflare Access» diventa **«Header»** (riepilogo «No» / «N attivi») e apre una pagina con l'interruttore «Connessione tramite Cloudflare Access», le due voci predefinite `CF-Access-Client-Id` e `CF-Access-Client-Secret`, «Aggiungi header» in fondo all'elenco e «+» nella barra in alto; scorrendo a sinistra si toglie una riga. I valori dei nomi che sembrano segreti (secret, token, key, auth, password) sono nascosti, con l'occhio. Avvisi per nome mancante o non valido (token HTTP), header gestiti dall'app (Authorization, Content-Type…) e nomi doppi. Con l'interruttore spento gli header restano salvati ma non partono. Lo stesso elenco compare nel modulo di collegamento (Altro e walkthrough). Modello preso dall'app iCloud Control (`CustomHeader`).
  Salvataggio nel Keychain: `gw.headers` (JSON) e `gw.headers-on`; le build fino alla 25 tenevano solo `gw.cf-id` e `gw.cf-secret`, che diventano le due voci predefinite (interruttore acceso se c'era il token) e si cancellano al primo salvataggio della pagina nuova.
  File: `WellnessBooking/Core/CustomHeader.swift` (nuovo), `Core/BookingEngine+Server.swift` (`gatewayHeaders`, `gatewayHeadersOn`, `activeGatewayHeaders`, `saveGatewayHeaders`; tolti `cfAccess*` e `setCloudflareAccess`), `Views/ServerViews.swift` (`HeaderRows`, `HeadersView` al posto di `CloudflareAccessView`, `ServerLoginFields`), `Views/MoreView.swift`, `Localizable.xcstrings` (16 testi nuovi in en/es/fr/de, 6 tolti perché non più usati).
  Prova: build Debug per il simulatore riuscita (Xcode 27.2); app nel simulatore iPhone 18 Pro collegata al gateway finto `scripts/mockui.py` attraverso un proxy che registra gli header. Interruttore spento → parte solo `Authorization`; acceso, con i due valori di prova e un terzo header `X-Prova-Header` aggiunto con «Aggiungi header» → tutti e tre su ogni richiesta (`/healthz`, login, `/me`, profili, lezioni, prenotazioni); dopo il riavvio dell'app restano salvati e partono già dal login; riepilogo «3 attivi»; interruttore spento e Salva → di nuovo solo `Authorization`, riepilogo «No». Non provati: il passaggio dalle chiavi vecchie `gw.cf-id`/`gw.cf-secret` (nel Keychain del simulatore non si possono scrivere da fuori), le righe nel modulo di collegamento con l'interruttore acceso (il simulatore si è chiuso) e lo scorrimento per togliere una riga. Non ancora su TestFlight: versione e build invariate (1.2.0, 25).

## 2026-11-16
- **Wiki: nuova pagina `Changelog.md`** in inglese (come le wiki di wellness-gateway e Unraid Drive), una sezione per build TestFlight ricavata dai 35 commit, con link in `_Sidebar.md` e in `Home.md`; rimanda a questo `changelog.md` per il dettaglio dei commit. Controllato: nessun rimando al vecchio `CHANGELOG.md` nelle cartelle WellnessBooking e WellnessGateway.
- Nuovo `changelog.md`: storia ricostruita dai commit (strumento `tools/changelog_da_git.sh` della cartella Claude); da qui in poi ogni commit aggiunge la sua voce in cima.

## 2026-11-07
- release.sh: kit App Store Connect relativo al repo invece del percorso fisso di LocalData (`9abfe98`)

## 2026-10-31
- 1.2.0 (25): two opening attempts shown (Prenoto … e alle …), second time in the rule editor, today's classes stay visible (ended greyed, participants only), member classes upcoming/past with cyclic class↔member navigation; Debug -mockGateway for simulator tests (`67d1811`)

## 2026-10-29
- 1.2.0 (24): tap a member photo to enlarge it (pinch/double tap), name and surname as headline with nickname below; Debug -demoParticipants screen for simulator tests (`c8e926e`)
- 1.2.0 (23): members show first and last name from the gateway (public profiles), search by name (`d58ffe0`)
- 1.2.0 (22): stima dell'orario come il gateway, mai prima dell'apertura comunicata dal centro (`df5dbba`)
- 1.2.0 (21): regole del gateway con data di validità e limite settimanale (Reformer 07:01 dal 1/11, max 2 a settimana); orario previsto dalle regole del gateway nella scheda lezione (`14a9b08`)

## 2026-10-12
- 1.2.0 (20): Persone del centro (classifica MOVEs settimanale/mensile, compagni di corso, scheda socio con storico) e sezione Partecipanti nella scheda lezione (`1a599ce`)

## 2026-10-10
- 1.1.0 (19): scheda profilo leggibile (nome e cognome insieme, date e lingua formattate, unità tradotte, ID e dati tecnici a scomparsa) (`a358486`)

## 2026-10-09
- 1.1.0 (18): Rimuovi disdice anche su mywellness (prenotazione o lista d'attesa), conferma e riepilogo; Stop ricorrenza disdice le future (`be917a0`)

## 2026-10-08
- 1.1.0 (17): impostazioni dello scheduler personali per ogni utente (modificabili da tutti, Torna alle predefinite) (`f4a9d21`)
- 1.1.0 (16): Scheduler del gateway scorre anche per gli utenti non amministratori (disabilitati solo i controlli, non la Form) (`7b29341`)
- 1.1.0 (15): etichette per i campi reali del profilo mywellness (nome account, lingua, impostazioni regionali, fuso orario), ID tecnici nascosti (`0c603ba`)
- 1.1.0 (14): più centri Technogym per account (selettore centro, sezione Centri nel profilo, aggiungi/rimuovi centro); release con chiave API ASC (`107e204`)
- 1.1.0 (13): scheda Il mio profilo mywellness (tutti i dati Technogym), impostazioni osservazione (normale/vicino alla lezione), testi quota separata (`098e09c`)

## 2026-10-07
- 1.1.0 (12): connessione al gateway stabile (refresh al rientro in primo piano, doppio tentativo health, nessun logout per 401 sporadici, polling anche se avviata offline) (`b3eee66`)

## 2026-10-04
- 1.1.0 (11): isolamento utente (login selfOnly), stato gateway solo in Altro, contatori nel footer, versione (`78d2907`)
- Scheduler gateway: intervallo minimo 15 s (allineato a v0.1.11) (`84a996b`)
- 1.1.0 (10): limiti per regola con contatori, ora della regola sempre applicata (`354dc93`)

## 2026-10-03
- 1.1.0 (9): fix rimozione lezioni (id doppiamente codificato), flag 'solo prenotabili' in barra, regole con nome prioritarie (`4412ac7`)
- 1.1.0 (8): identità e foto profilo mywellness, avatar; menu profili solo per amministratori (`971f40f`)
- 1.1.0 (7): esci dalla lista d'attesa, occhio sui campi password (`232b82e`)
- 1.1.0 (6): profilo personale di default (salvo scelta esplicita), elementi filtrati per profilo, check gateway online via /healthz, scheda gateway solo in Altro (`67097b0`)
- 1.1.0 (5): invito a collegare il proprio account mywellness, avviso quando si vede il profilo di un altro (`50ebfaa`)
- 1.1.0 (4): connessione tramite Cloudflare Access (service token), messaggi d'errore Access (`5b8a6b2`)
- 1.1.0 (3): profilo personale dell'utente del gateway selezionato di default, toggle 'È il mio account mywellness' (`e5ea735`)
- README 1.1 (`b996b2c`)
- 1.1.0 (2): modalità server wellness-gateway (profili multipli, prenotazioni 24h, disdetta anche di prenotazioni esterne, sync disdette, push APNs), immagini classi, solo iPhone+Watch, LAN http, traduzioni (`32ef100`)
- release.sh: firma cloud con la sessione Xcode, app id ASC; README TestFlight (`16babe4`)
- scripts/release.sh: archive, export e upload su TestFlight (`d4a8839`)
- Regole di apertura: nomi inseriti dall'utente, regola vuota ignorata (`6c0a6c6`)
- Widget multi-misura, App Intents, azioni rapide, lingue en/es/fr/de, regole di apertura per classe, Password AutoFill, background tasks, licenza MIT (`377f3e4`)
- README: scheda lezione e limite prenotazioni (`d9fbe69`)
- Scheda lezione con scheduler, giorni di anticipo regolabili, limite prenotazioni attive (5), 'Osservazione' al posto di watchdog, elenco completo classi (`1022a87`)
- Wellness Booking: app iOS + Watch per prenotazione automatica lezioni mywellness (`802e9c8`)
