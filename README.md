# Lux

Due telefoni si scambiano messaggi brevi di testo senza rete: uno accende e spegne il flash, l'altro li legge con la fotocamera. Android e iOS, una sola schermata.

## Come si parla

I telefoni stanno vicini, al chiuso, fuori dal sole diretto.

- Chi ascolta punta la **camera frontale** sul flash dell'altro.
- Chi invia gira il **flash posteriore** verso quella camera e resta fermo finché la riga di stato non torna su `In ascolto`.

Durante l'invio la camera si spegne, perché flash e camera sullo stesso telefono non lavorano insieme. A trasmissione finita l'ascolto riparte da solo. Se i due inviano nello stesso momento, i messaggi si perdono: parla uno, l'altro tiene la camera sul flash.

Una frase da una decina di lettere resta accesa una ventina di secondi. Il pacchetto viene ripetuto quattro volte e il ricevitore mostra il testo alla prima copia integra.

## La chat

Sotto il titolo la riga di stato vale `In ascolto`, `Invio…` o `Camera non disponibile`.

I messaggi ricevuti stanno a sinistra, quelli inviati a destra. Il campo mostra già il testo che partirà: maiuscolo, senza accenti, solo lettere e spazi. `città` diventa `CITTA`. Al massimo 31 caratteri. I messaggi restano solo nella sessione: chiudere l'app li cancella.

Lo schermo non va in standby finché la chat è aperta. Il permesso della camera è quello di sistema; se viene negato, l'invio si disabilita.

## Sul filo

Ogni lettera è un numero da 5 bit (`A` = 0 … `Z` = 25, spazio = 26), preceduto da un lampo di avvio. Senza quel lampo una serie di `A` sarebbe identica al flash spento. Il pacchetto è buio, preambolo, lunghezza, lettere, CRC-16 e uno stop. Il dettaglio è in [docs/progettazione.md](docs/progettazione.md).

## Avvio

```bash
flutter pub get
flutter run
```

Servono due telefoni, uno Android e uno iOS oppure due dello stesso sistema. `flutter test` esegue i test di codec, link e chat senza usare la camera.
