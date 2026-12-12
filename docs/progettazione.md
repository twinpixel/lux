# Lux — progettazione

App Flutter per Android e iOS. Due telefoni si scambiano messaggi brevi di testo: uno accende e spegne il flash, l'altro li legge con la fotocamera. Nessuna rete, nessun account, nessun server.

La prima versione è una sola schermata, la chat.

## Come si usa

I telefoni si guardano a poca distanza, al chiuso, fuori dal sole diretto.

- Chi ascolta tiene la **camera frontale** puntata sul flash dell'altro.
- Chi invia gira il **flash posteriore** verso quella camera e resta fermo per tutta la trasmissione.

Il flash e la camera sullo stesso telefono non lavorano insieme. Durante l'invio l'ascolto si chiude; a trasmissione finita la camera si riapre da sola. Se i due inviano nello stesso momento, i messaggi si perdono: parla uno, l'altro tiene la camera sul flash.

Una frase da una decina di lettere resta accesa qualche secondo e viene ripetuta quattro volte. Il telefono che ascolta mostra il testo al primo pacchetto integro.

## Schermata

Una pagina sola. Lista dei messaggi, riga di stato, campo di testo, invio.

```
┌──────────────────────────┐
│ Lux                      │
│ In ascolto               │
├──────────────────────────┤
│ CIAO                     │
│                 OK       │
│                          │
├──────────────────────────┤
│ [ messaggio          ] > │
└──────────────────────────┘
```

- I messaggi ricevuti stanno a sinistra, quelli inviati a destra. Solo il testo, niente avatar, orari o spunte di consegna.
- La riga sotto il titolo vale `In ascolto`, `Invio…` o `Camera non disponibile`.
- Il campo mostra già il testo che partirà: maiuscolo, senza accenti, solo lettere e spazi. `città` diventa `CITTA` mentre si scrive.
- Lunghezza massima 31 caratteri, dopo la normalizzazione.
- Invio vuoto non fa nulla. Un secondo invio, mentre il flash sta ancora lavorando, viene ignorato.
- Il messaggio inviato compare subito nella lista, con la riga di stato su `Invio…`. A fine trasmissione resta il testo e la riga torna su `In ascolto`.
- Lo schermo non va in standby finché la chat è aperta.
- I permessi camera sono quelli di sistema. Se l'utente li nega, la riga di stato lo dice e l'invio resta disabilitato.
- I messaggi vivono nella sessione. Chiudere l'app li cancella.

## Testo sul filo

Ogni simbolo porta 5 bit di dato, preceduti da un chip sempre acceso. Sul filo un simbolo dura quindi 6 chip. Il bit di avvio serve perché `A` vale `00000`: senza quel lampo, una serie di A è identica al flash spento e il ricevitore non distingue il messaggio dal buio fra un pacchetto e l'altro.

I 5 bit sono il numero del simbolo, dal bit più significativo.

| Valore | Simbolo | Chip (avvio + 5 bit) |
|---|---|---|
| 0–25 | A–Z | `1` + valore su 5 bit |
| 26 | spazio | `1 11010` |
| 27–31 | inutilizzati | — |

Esempi: `A` è `100000`, `B` è `100001`, `Z` è `111001`, lo spazio è `111010`.

Normalizzazione, applicata dal campo di testo e di nuovo prima di codificare:

1. Scomposizione Unicode (NFD) e rimozione dei segni combinanti, così gli accenti cadono.
2. Maiuscolo.
3. Si tengono `A`–`Z` e lo spazio. Il resto si scarta.
4. Spazi multipli diventano uno solo. Spazi in testa e in coda si tolgono.
5. Oltre i 31 caratteri si taglia.

`È già lì` diventa `E GIA LI`.

## Pacchetto

I chip sono solo acceso (`1`) o spento (`0`). La durata di un chip è fissa: **80 ms**. A 30 fotogrammi al secondo il ricevitore ne vede almeno due per chip e decide a maggioranza sul centro del chip. Il valore sta in una costante, `chipDuration`. Dopo la prova sui telefoni veri si abbassa se entrambi tengono i bit; non si contratta messaggio per messaggio.

```
buio | preambolo | lunghezza | lettere | CRC | stop
```

| Campo | Chip | Contenuto |
|---|---|---|
| Buio | 12 | tutti `0`. Più lungo di qualsiasi serie di zeri nei dati: un simbolo ha al massimo 5 zeri di fila |
| Preambolo | 8 | `10101010` |
| Lunghezza | 6 | un simbolo. Il valore è il numero di lettere, da 1 a 31 |
| Lettere | 6 ciascuna | i simboli del testo, in ordine |
| CRC | 16 | CRC-16 sul carico, bit più significativo per primo |
| Stop | 1 | sempre `1`, così il CRC che termina con degli zeri non si confonde col buio successivo |

Il CRC copre il valore a 5 bit della lunghezza e i valori a 5 bit delle lettere, concatenati in quest'ordine, bit più significativo per primo. I bit di avvio e lo stop non entrano nel calcolo. I bit si impacchettano in byte da sinistra; l'ultimo byte si completa con zeri a destra.

Parametri, CRC-16/CCITT-FALSE:

- polinomio `0x1021`
- valore iniziale `0xFFFF`
- niente riflessione in ingresso né in uscita
- xor finale `0x0000`

Un pacchetto con il CRC sbagliato si butta. La correzione è la ripetizione: lo stesso pacchetto parte **4 volte**, ciascuna separata dal buio iniziale. Il ricevitore mostra il testo alla prima copia buona e ignora le copie identiche finché non vede un nuovo buio lungo e passa almeno mezzo secondo. Due invii veri della stessa frase, distanziati, restano due messaggi.

`CIAO` sul filo: 12 + 8 + 6 + 24 + 16 + 1 = 67 chip, circa 5 secondi a 80 ms. Quattro copie stanno intorno ai 20 secondi. È il costo del flash del telefono, che via API non supera qualche decina di hertz in modo affidabile.

Chi invia programma gli istanti su un orologio monotonico: il chip `i` scatta a `t0 + i * chipDuration`, non "aspetta 80 ms dopo il precedente". Su iOS il lock della torcia si prende una volta per tutto il pacchetto. Su Android si usa `CameraManager.setTorchMode`, senza aprire una sessione camera solo per il lampo.

## Ricezione

La camera frontale è aperta in ascolto, flash spento, esposizione, bilanciamento del bianco e fuoco bloccati. I numeri esatti di esposizione e ISO si fissano alla prima prova che funziona a circa 30 cm e diventano costanti: l'automatico sposta la soglia chiaro/scuro a metà messaggio.

Ogni frame non arriva a Dart come immagine. Il lato nativo misura due medie di luminanza e manda solo quelle, con il timestamp del frame: il centro dell'inquadratura e un angolo buio, lontano dal flash. Un chip è acceso se il centro supera il riferimento scuro di un rapporto fisso (partenza: centro > riferimento × 1,8), poi la maggioranza dei frame il cui centro cade dentro quel chip.

La macchina a stati del decodificatore:

1. **Cerca.** Aspetta almeno 8 chip spenti e poi il preambolo `10101010`.
2. **Aggancia.** Il periodo è la mediana degli intervalli fra i fronti di salita del preambolo. I chip successivi si campionano a metà periodo dall'ultimo fronte.
3. **Legge.** Un simbolo: il primo chip deve essere `1`, i cinque dopo sono il valore. Poi lunghezza, lettere, 16 bit di CRC, chip di stop a `1`.
4. **Verifica.** CRC giusto: emette il testo. CRC sbagliato, stop spento, lunghezza fuori da 1–31 o bit di avvio mancante: scarta e torna a cercare.

## Architettura

Flutter stable, Dart 3, Material 3. La UI è un `StatefulWidget`. Il codec e lo stato della chat stanno in Dart. Camera e flash stanno nel codice nativo, dietro due canali.

```
lib/
  main.dart
  chat/
    chat_page.dart          schermata unica
    chat_controller.dart    lista, stato, invio
    message.dart
  codec/
    alphabet.dart           normalizza, simbolo ↔ carattere
    packet.dart             testo ↔ lista di chip
    crc16.dart
  link/
    optical_link.dart       ascolto e invio
```

`OpticalLink` espone un `Stream<String>` dei testi accettati e un `Future<void> send(String)` che completa a fine delle quattro copie. Il controller, all'apertura, fa partire l'ascolto. Su invio ferma l'ascolto, trasmette, poi riapre la camera.

Canali:

- Method channel `lux/torch`: `start`, `set` con un booleano, `stop`.
- Event channel `lux/frames`: per ogni frame `{ t, center, dark }`, con `t` in microsecondi.

`android/` (Kotlin) e `ios/` (Swift) implementano gli stessi due canali. Nessun plugin generico del flash: il tempo degli impulsi è il prodotto, e va tenuto nel codice nostro.

Permessi e vincoli:

- iOS: `NSCameraUsageDescription`. Torcia con `AVCaptureDevice.setTorchModeOn`, una lock per pacchetto.
- Android: permesso `CAMERA`, `minSdk` 24, torcia con `CameraManager.setTorchMode`.
- Niente permesso di rete. Dal manifest di release si toglie `INTERNET`, che il template Flutter mette di default.
- Schermo acceso con `wakelock_plus` finché la pagina è visibile.

## Test

Il codec si prova senza telefoni. I test di `alphabet`, `crc16` e `packet` coprono:

- la normalizzazione (`È già lì` → `E GIA LI`, taglio a 31, stringa vuota);
- il giro completo testo → chip → testo, incluse frasi di sole A e frasi con spazi;
- un CRC alterato di un chip, che deve essere scartato;
- quattro copie identiche, che diventano un solo messaggio, e due invii separati dalla stessa frase, che restano due.

La prova vera è su un Android economico e un iPhone, al buio, a una trentina di centimetri: `CIAO`, una frase con spazi, una di 31 A. Si misura quanti pacchetti su quattro arrivano integri. Se arrivano tutti, si può abbassare `chipDuration` e ripetere la stessa prova.

## Ordine di costruzione

1. Codec e test, senza camera.
2. Chat collegata a un link finto che rimanda indietro i chip, per vedere la schermata.
3. Flash e camera su Android.
4. Flash e camera su iOS.
5. Prova con due telefoni e, se regge, riduzione di `chipDuration`.
