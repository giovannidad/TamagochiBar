# TamagochiBar

Un Tamagotchi che vive nella **Touch Bar** del MacBook Pro. Ogni uovo genera una creatura in pixel art diversa, con forma e colori casuali. Si gioca solo con i tocchi sulla barra.

![La Touch Bar con il pet](docs/screenshots/touchbar-1.png)
![Il pet si è spostato](docs/screenshots/touchbar-2.png)

Mentre usi Claude, il pet lavora al cantiere:

![Il pet costruisce una casa](docs/screenshots/touchbar-lavoro.png)

*(Screenshot reali della Touch Bar di un MacBook Pro 16" del 2019.)*

## Cosa fa

- **Pixel art casuale:** ogni nascita genera una creatura simmetrica diversa (orecchie, antenne, corna, piedi, pancia, strisce, macchie) con una palette di colori casuale che dura tutta la vita.
- **Ciclo di vita:** uovo → baby → bambino → adulto → (se trascurato, o di vecchiaia) morte. Dopo la morte puoi far nascere un nuovo uovo.
- **Animato:** il pet passeggia per la barra, sbatte le palpebre, dorme, mangia, salta e si arrabbia o piange quando sta male. Se gli serve qualcosa compare un fumetto con l'icona del bisogno.
- **Modalità lavoro:** quando usi l'app **Claude** per Mac il pet indossa l'elmetto e si mette a lavorare, facendo finta di costruire qualcosa (una casa, una torre o un razzo, a rotazione). Appena cambi app torna a passeggiare.
- **Contatore dei giorni** di vita (☀️), **velocità di rete** in download (↓) e upload (↑) e **percentuale della batteria** (🔋, ⚡️ in carica, 🔌 a rete) a destra della barra.
- **Sempre visibile:** la barra resta mostrata sopra le altre app.
- **Vive nella barra dei menu** in alto: niente icona nel Dock. L'icona in alto è la sagoma bianca del pet attuale (bianca sulla barra scura, nera su quella chiara) e apre il menu (mostra sulla Touch Bar, avvia al login, esci).
- **Avvio automatico** al login, con salvataggio dello stato.
- **Pochissima batteria:** ridisegna solo quando cambia qualcosa, scende a 1 fotogramma al secondo quando il pet dorme e ferma tutti i timer a schermo spento o Mac in stop.

Icona nella barra dei menu (anteprima, dall'uovo all'adulto):

![Icona bianca nella barra dei menu](docs/screenshots/menubar.png)

![Galleria di creature](docs/screenshots/gallery.png)

![Stati: uovo, crescita, sonno, malattia, tomba](docs/screenshots/states.png)

## Come si gioca

Tutto con i tocchi sulla Touch Bar.

| Tocco | Effetto |
| --- | --- |
| Il pet | Ci giochi: salta e fa i cuoricini (+felicità). Se è un uovo lo scaldi e si schiude prima. |
| 🍎 | Dai da mangiare (+sazietà). Rifiutato se dorme o è sazio. |
| 🎾 | Giochi di più: tre salti, molta felicità, ma consuma fame ed energia. |
| 🧹 | Pulisci le cacche. |
| 💡 | Spegni la luce (dorme) o la riaccendi (☀️ lo sveglia). |
| 💊 | Cura il pet quando è malato (attivo solo in quel caso). |
| 🥚 | Nuovo uovo (attivo solo dopo la morte). |

In alto a sinistra: i cuori sono la felicità, le mele la sazietà e la barretta blu l'energia. A destra dei pulsanti: ☀️ giorni di vita, poi ↓ e ↑ la velocità di rete e infine la batteria (rossa sotto il 20%).

### Tempi di gioco

| Evento | Tempo reale |
| --- | --- |
| Schiusa dell'uovo | 30 secondi |
| Baby → bambino | 10 minuti |
| Bambino → adulto | 1 ora |
| Morte per fame | 30 minuti a stomaco vuoto |
| Morte per malattia | 20 minuti senza cure |
| Morte per vecchiaia | 12 ore da adulto |
| Un "giorno" del contatore | 1 ora |

I valori sono costanti in [`Sources/Pet.swift`](Sources/Pet.swift) e si possono modificare.

Quando il Mac è spento o in stop il pet "sonnecchia": il tempo passa a un sesto della velocità e non può morire, così non lo ritrovi morto al mattino.

## Requisiti

- Un MacBook Pro con Touch Bar (testato su MacBook Pro 16" 2019, macOS 26).
- Xcode Command Line Tools (`xcode-select --install`) per compilare.

## Installazione

### Dal sorgente

```bash
git clone https://github.com/giovannidad/TamagochiBar.git
cd TamagochiBar
./install.sh
```

`install.sh` compila l'app, la copia in `/Applications` e la avvia. Alla prima apertura si registra da sola tra gli elementi di login (puoi disattivarlo dal menu **Avvia al login**, o da Impostazioni di Sistema → Generali → Elementi login).

Solo compilare, senza installare:

```bash
./build.sh            # crea build/Tamagochi.app
```

### Pacchetto distribuibile

```bash
./package.sh          # crea dist/Tamagochi.zip e dist/Tamagochi.dmg
```

L'app è firmata in modo *ad hoc* (non con un Apple Developer ID): su un altro Mac, al primo avvio fai clic destro → **Apri**.

### Se la barra non si vede

- Clicca l'icona del pet nella barra dei menu in alto → **Mostra sulla Touch Bar**.
- Tocca l'icona uovo nella Control Strip.

## Come funziona

- **Interfaccia:** `NSTouchBar` con una vista personalizzata che disegna a mano la pixel art (1 pixel di gioco = 2 punti) e sei pulsanti. Per tenerla visibile sopra le altre app usa le stesse API private di macOS di MTMR e Pock (`presentSystemModalTouchBar`).
- **Creature:** un seed casuale genera una creatura simmetrica a mezza griglia, poi specchiata e contornata. Gli stessi geni producono le tre taglie (8, 10 e 14 pixel).
- **Simulazione:** stato del pet con fame, felicità, energia, cacca, sonno e malattia; aggiornato ogni 5 secondi e salvato in `~/Library/Application Support/Tamagochi/state.json`.
- **Rete:** i contatori byte delle interfacce `en*` (Wi-Fi/Ethernet) campionati ogni 2 secondi.

### Struttura del progetto

| File | Contenuto |
| --- | --- |
| `Sources/Pet.swift` | Modello e simulazione (stati, tempi, azioni, salvataggio) |
| `Sources/Sprite.swift` | Generazione della pixel art, palette, icone |
| `Sources/SceneView.swift` | Scena animata disegnata sulla barra |
| `Sources/TouchBar.swift` | Pulsanti, contatori e presentazione sulla Touch Bar |
| `Sources/Network.swift` | Velocità di rete |
| `Sources/Battery.swift` | Percentuale della batteria |
| `Sources/Snapshot.swift` | Modalità di prova senza Touch Bar |
| `Sources/main.swift` | Avvio, menu, avvio al login, gestione pausa/ripresa |
| `build.sh`, `package.sh`, `install.sh` | Compilazione, pacchetti e installazione |

### Anteprima senza Touch Bar

```bash
./build/Tamagochi.app/Contents/MacOS/Tamagochi --snapshot build/snap
```

Salva `gallery.png` e `states.png` con la scena in vari stati.

## Limiti noti

- Usa **API private** di macOS: non sono ufficiali, quindi un aggiornamento del sistema potrebbe romperle e l'app non è adatta al Mac App Store.
- Funziona solo sui Mac con Touch Bar.

## Disinstallare

1. Dal menu dell'icona in alto disattiva **Avvia al login**, poi scegli **Esci da Tamagochi**.
2. Elimina `/Applications/Tamagochi.app`.
3. Facoltativo: elimina lo stato salvato `~/Library/Application Support/Tamagochi`.
