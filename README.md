# Litcaps

<p align="center">
  <img src="Docs/icon-default.png" width="180" alt="Icona di Litcaps, aspetto chiaro">
  <img src="Docs/icon-dark.png" width="180" alt="Icona di Litcaps, aspetto scuro">
</p>

<p align="center">
  <a href="https://github.com/TommyPuruu/Litcaps/releases/latest/download/Litcaps.dmg"><b>Scarica Litcaps per macOS (DMG)</b></a><br>
  macOS 26 o successivo · Apple Silicon · tastiera SK61 con chip WT59F164
</p>

**Litcaps** è un'app nativa per macOS che gestisce la tastiera **SK61**: luci, temi, effetti mentre si scrive, animazione di accensione e funzione dei tasti. Funziona insieme a un **firmware riscritto per il Mac**, incluso nell'app, che sostituisce quello di fabbrica. Le impostazioni restano salvate nella tastiera: funzionano anche ad app chiusa.

Scritta in Swift, con SwiftUI e Core Animation; il firmware è in C. Niente account, internet o telemetria.

<p align="center">
  <img src="Docs/temi.png" width="820" alt="Pagina Temi: un tema personale con W A S D a colore fisso e le miniature dei temi">
</p>

| Luci | Scrittura |
| :---: | :---: |
| <img src="Docs/luci.png" width="440" alt="Effetto Equalizzatore con luminosità, velocità, stile, barre e colori"> | <img src="Docs/scrittura.png" width="440" alt="Effetto Onda mentre si scrive, aspetto chiaro"> |

<p align="center">
  <img src="Docs/tasti.png" width="620" alt="Pagina Tasti: caratteri personalizzati, configurazioni salvate e tasti freccia">
</p>
<p align="center"><sub>Schermate con dati di esempio.</sub></p>

> **Attenzione:** caricare questo firmware cancella per sempre quello di fabbrica, che non si può salvare prima. Fallo a tuo rischio e solo se la tua SK61 monta il chip **Weltrend WT59F164**: modelli con un nome simile possono avere un chip diverso.

---

## Funzionalità

### Temi
- **19 temi pronti**, tra cui Purple Moon, Fiamma viola, Aurora, Equalizzatore, Acquerello, Gemme e Vortici, con miniature che mostrano i colori veri dell'effetto.
- **Temi personali:** si parte da un tema pronto o da zero, con qualsiasi effetto. Si possono modificare ed eliminare.
- **Tasti a colore fisso:** in ogni tema si scelgono i tasti che tengono il loro colore (per esempio W A S D), mentre gli altri si muovono.

### Luci
- **16 effetti:** colori dei tasti, respiro, ciclo, onda, spirale, plasma, pioggia, stelle, fuoco, cometa, luna, equalizzatore, acquerello, gemme, vortici e cerchi, con luminosità, velocità, dimensione, direzione e colori.
- **Equalizzatore** a barre verticali in 7 stili: misto, lento, veloce, barre basse, barre alte, bassi forti e onda. È un'animazione, non ascolta l'audio.
- **13 effetti di scrittura:** luce, onda, macchia, croce, laser, mappa di calore, ombra, fuochi d'artificio, cerchi nell'acqua, vortice, fulmine, scintille e prisma, con luminosità separata.
- **6 animazioni di accensione**, con i colori del tema, nessun colore o un colore a scelta.

### Tasti
- **Carattere di ogni tasto:** un tasto assegnato si comporta come l'originale. Con `<` si ottiene `>` premendo ⇧ e `≤` premendo ⌥.
- **Frecce** al posto di ⌘ ⌥ ⌃ a destra e di ⇧ destro (o del tasto `-`).
- **Funzioni nella fila in alto:** luminosità, volume e musica senza premere fn.
- **Configurazioni:** si salvano più disposizioni dei tasti e si richiamano con un clic. Si possono rivedere e ripristinare i tasti originali.
- **Blocco maiuscole:** tempo di pressione e colore della spia regolabili.

### Anteprima dal vivo
Il disegno mostra ciò che fa la tastiera, usando **lo stesso codice C del firmware**, e i tasti si accendono mentre si scrive.

### Aggiornamento del firmware
Il pulsante **Aggiorna…** carica il firmware incluso nell'app, dopo averne controllato l'impronta SHA-256. Parte solo tenendo premuti **⇧ sinistro + ⇧ destro + fn** sulla tastiera.

---

## Il firmware

La base è [open-sk61](https://github.com/Invades/open-sk61), un firmware libero per questa tastiera. Il lavoro fatto qui:

1. **Chip e recupero.** Chip identificato dalla scheda e verificata la modalità di recupero di fabbrica (CDBoot), che non viene mai sovrascritta.
2. **Tasti da Mac.** ⌃ ⌥ ⌘ nell'ordine del Mac, layout italiano, fila delle funzioni, tasto Globo e risveglio dallo stop, con i codici USB che macOS riconosce.
3. **Orologio interno.** Andava a circa il 37 % della velocità giusta: il timer si fermava invece di ripartire da zero. Corretto e misurato sulla tastiera.
4. **Canale di servizio chiuso.** Quello di partenza (VIA) permette al computer di leggere i tasti premuti e di registrare macro. È stato sostituito con pochi comandi per luci e impostazioni: la tastiera **non comunica mai i tasti premuti** fuori dalla normale digitazione.
5. **Conferma fisica.** Nuovi caratteri e aggiornamenti si autorizzano solo premendo tasti sulla tastiera: un programma da solo non può farlo. Macro, ⌘ e ⌃ non sono assegnabili.
6. **Motore degli effetti.** Riscritto in aritmetica intera per un chip a 24 MHz con 8 KB di RAM, con effetti di sfondo, di scrittura e di accensione sovrapponibili.
7. **Memoria.** Impostazioni salvate nella tastiera con controllo degli errori e conversione automatica dalle versioni precedenti.

---

## Architettura

```mermaid
flowchart LR
    subgraph App["Litcaps (Swift)"]
        UI["SwiftUI<br/>Temi · Luci · Scrittura · Avvio · Tasti"] --> M["Modello"]
        M --> D["Disegno<br/>Core Animation"]
        FX1["effects.c"] --> D
    end
    M -->|"USB HID, canale di servizio"| V["via.c"]
    M -->|aggiornamento| C["Caricatore (C++)"] --> B["CDBoot<br/>di fabbrica"]
    subgraph FW["Firmware SK61 (C)"]
        V --> S["Impostazioni<br/>memoria flash"]
        S --> FX2["effects.c"] --> L["LED"]
        K["Tasti"] --> R["Mappa dei tasti"] --> H["Tastiera USB"]
        K --> FX2
    end
```

| Percorso | Contenuto |
|---|---|
| `App` | App in Swift e icona di Icon Composer |
| `Firmware` | Codice del firmware e, in `bin`, la versione compilata inclusa nell'app |
| `Caricatore` | Programma in C++ che scrive il firmware attraverso CDBoot |
| `Tests` | Prove del firmware e dell'app con una tastiera simulata |

### Consumi
- **Zero lavoro da fermo:** senza effetti animati, o con la finestra nascosta, l'app non ridisegna nulla.
- **Nessun controllo a intervalli:** è macOS ad avvisare quando la tastiera viene collegata.
- **Fluida quando serve:** 60 fotogrammi al secondo mentre si scrive o si cambia qualcosa, 30 per gli effetti di fondo. Con un effetto animato usa circa il **4 % di un core**, contro il 22 % della prima versione (misurato su un Mac con Apple Silicon).

### Privacy
Litcaps vede i tasti premuti solo mentre la sua finestra è in primo piano, per l'anteprima, e non li registra. Non chiede il permesso *Monitoraggio input* e non si collega a internet.

---

## Installazione
1. [Scarica `Litcaps.dmg`](https://github.com/TommyPuruu/Litcaps/releases/latest/download/Litcaps.dmg), aprilo e trascina **Litcaps** in **Applicazioni**.
2. L'app non è autenticata da Apple: al primo avvio macOS la blocca. Vai in Impostazioni di Sistema › Privacy e sicurezza e scegli **Apri comunque**.

Temi e configurazioni si salvano in `~/Library/Application Support/Litcaps`. Se l'app sta su un disco esterno, si salvano accanto all'app.

### Prima volta, da una SK61 con il firmware di fabbrica
Leggi l'avviso in alto, collega la tastiera e usa il caricatore incluso:

```bash
/Applications/Litcaps.app/Contents/Helpers/caricatore flash /Applications/Litcaps.app/Contents/Resources/firmware.bin --timeout-ms 10000
```

Gli aggiornamenti successivi si fanno dall'app.

### Se la tastiera non risponde
Scollegala e ricollegala tenendo premuto **Esc**: entra in modalità di recupero e Litcaps propone **Ripristina…**.

Se invece sono i tasti personalizzati a creare problemi, tieni premuti **⇧ sinistro + ⇧ destro + Esc** per 3 secondi per toglierli.

## Compilazione
Serve Xcode 26 o successivo.

```bash
./build.sh       # crea Litcaps.app
./test.sh        # 196 controlli sul firmware e 69 sull'app, senza tastiera
./make-dmg.sh    # crea Litcaps.dmg accanto alla cartella
```

Il firmware è già compilato in `Firmware/bin`. Per rifarlo servono `nds32le-elf-gcc` (usato GCC 15.2.0) e `./Firmware/compila.sh`, con il percorso del compilatore in `local.env`.

## Limiti noti
- Il firmware 4.6 e l'aggiornamento dal pulsante dell'app sono stati provati su una SK61 vera.
- I caratteri sono quelli del layout italiano.
- macOS tiene il blocco maiuscole separato per ogni tastiera: attivarlo sulla SK61 non accende la spia di quella del Mac.
- In modalità di recupero la tastiera accetta qualsiasi firmware: è il comportamento di fabbrica.

## Icona
Documento di **Icon Composer** (`App/Litcaps.icon`) in stile Liquid Glass: un tasto di vetro con la L, in versione chiara e scura che macOS sceglie in automatico. È disegnata appositamente in SVG.

## Riconoscimenti
Firmware di partenza e caricatore: [open-sk61](https://github.com/Invades/open-sk61), licenza WTFPL. SF Pro e SF Symbols, usati nell'interfaccia, sono di Apple Inc. Progetto personale non ufficiale, senza legami con Apple, Epomaker, Skyloong o Weltrend.

## Licenza
© 2026 TommyPuruu. **Tutti i diritti riservati.** Il codice è pubblico solo per consultazione: copia, modifica, distribuzione e riutilizzo richiedono l'autorizzazione scritta dell'autore. Le parti originali di open-sk61 restano alle loro condizioni. Vedi [LICENSE](LICENSE).
