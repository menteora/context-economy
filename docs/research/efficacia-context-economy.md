# Quanto è efficace context-economy

Ricerca del 24 dicembre 2026. Legenda: **[V]** verificato su fonte primaria o con prova locale, **[I]** mia inferenza, **[?]** non noto.

## Verdetto

**L'efficacia non è dimostrata, e per una parte del progetto un risparmio netto è improbabile.** Il repository non contiene alcuna misura propria: il registro delle automazioni è vuoto e non ci sono report. [V]

- **Idea di fondo: buona.** Contesto pulito tra attività, istruzioni persistenti corte e output filtrato sono in linea con la documentazione ufficiale.
- **`context-plan`: la parte più solida.** Serve a dare ordine e ripartenza ai lavori lunghi. Che costi meno token è da dimostrare. Lo script ha difetti da correggere prima di usarlo senza sorveglianza.
- **`context-retrospective`: la più debole nel rapporto costo/beneficio.** È lunga, gira nel momento più costoso della sessione e misura caratteri evitati, non il costo effettivo.
- **`context-reload`: quasi superflua.** L'hook `SessionStart` previsto dal progetto si riattiva già dopo `/clear` e compattazione.

Il segnale contrario più forte viene da un test indipendente su `rtk`, che applica la stessa idea di filtrare l'output: il contatore interno dichiarava 96,2 milioni di token risparmiati, ma il costo mediano per attività è salito del 7,6% a effort basso ed è rimasto invariato a effort alto ([JetBrains](https://blog.jetbrains.com/ai/2026/07/rtk-claude-code-token-savings/)). [V]

## Valutazione per skill

Token stimati come caratteri/4, quindi approssimati. Le sole descrizioni, presenti in ogni sessione, sommano circa 1.000 caratteri (~250 token): un costo trascurabile.

| Skill | Corpo caricato | Il meccanismo regge? | Giudizio |
|---|---:|---|---|
| `context-retrospective` | 20.425 byte, ~5.100 token | In parte | Da ridurre e misurare |
| `context-plan` | 4.333 byte, più 3.589 di template | Sì per l'isolamento, incerto per il costo | Da tenere e correggere |
| `context-reload` | 1.528 byte | Sì, ma duplica l'hook | Da eliminare o ridurre |

### context-retrospective

**Cosa regge**

- Il controllo leggero prima dell'audit completo (`SKILL.md:47-69`) e i registri caricati solo al bisogno seguono il caricamento progressivo consigliato ([skill](https://code.claude.com/docs/en/skills)).
- Filtrare log lunghi è consigliato ufficialmente, ma con un hook che agisce da solo ([costi](https://code.claude.com/docs/en/costs)). Qui invece Claude deve ricordarsi di usare lo script.
- Sfoltire `CLAUDE.md` è giusto: la documentazione consiglia meno di 200 righe ([memoria](https://code.claude.com/docs/en/memory)).

**Cosa non regge**

1. **Costa nel momento sbagliato.** Il corpo di una skill resta nel contesto per i turni successivi ([ciclo di vita](https://code.claude.com/docs/en/skills#skill-content-lifecycle)) e ogni richiesta rilegge la conversazione. Esempio illustrativo, non una misura: 25 richieste con 150.000 token in cache, a 0,1 volte il prezzo base, equivalgono a ~375.000 token di input. Evitare un output da 10.000 caratteri, riletto per 50 richieste, ne vale ~15.600. Servirebbero circa 24 casi evitati per andare in pari. [I]
2. **Usa il confronto sbagliato.** "Caratteri grezzi meno compatti" (`:109-111`) ignora i limiti di Claude Code: circa 30.000 caratteri per un comando riuscito, poi un'anteprima fino a 2.000; circa 10.000 per uno fallito ([Bash](https://code.claude.com/docs/en/tools-reference)). Oltre quei limiti il risparmio calcolato non esiste. La formula ignora anche cache, turni aggiuntivi e riletture. È lo stesso errore che JetBrains attribuisce a `rtk`.
3. **Rischia di non vedere il ciclo.** Il template mette la retrospettiva come ultima voce della catena (`PLAN_TEMPLATE.md:25`), quindi in una sessione nuova. Può recuperare le sessioni della catena da `sessions.log`, ma non quelle interattive. Inoltre il passo 6 può richiedere una domanda all'utente, impossibile in `claude -p`. [I]
4. **Può troncarsi.** Dopo una compattazione vengono ripristinati solo i primi 5.000 token di ogni skill: la coda, con il formato del report, è al limite. [I]
5. **Esegue codice non fissato.** `npx -y codeburn@latest` (`:271`) scarica ogni volta l'ultima versione, e `--apply --yes` modifica la configurazione. Il README dichiara che la CLI non invia telemetria ([codeburn](https://github.com/getagentseal/codeburn)); non l'ho verificato nel codice.
6. **Due dettagli tecnici sono imprecisi.**
   - Il percorso dei transcript sostituisce tutti i caratteri non alfanumerici, non solo `/` ([sessioni](https://code.claude.com/docs/en/sessions)).
   - Con un `CLAUDE.md` presente, `AGENTS.md` di norma non viene letto. Il "breve rimando" (`:87`) deve quindi essere un import `@AGENTS.md` ([memoria](https://code.claude.com/docs/en/memory#agents-md)).

### context-plan

**Cosa regge.** Ogni `claude -p` parte senza la conversazione precedente. File di avanzamento, una voce per volta e commit finale ricalcano l'[harness Anthropic per agenti di lunga durata](https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents). [V]

**Cosa limita il risparmio**

- **Avvio ripetuto.** Senza `--bare`, ogni `claude -p` ricarica `CLAUDE.md`, skill, hook e MCP ([headless](https://code.claude.com/docs/en/headless)), poi deve riesplorare il codice.
- **Cache sfavorita.** Sessioni successive condividono il prefisso solo se lo stato git iniziale coincide, commit recenti inclusi ([cache](https://code.claude.com/docs/en/prompt-caching#cache-scope)). Lo script crea un commit prima di ogni sessione (`run-plan-chain.sh:115`), quindi lo cambia sempre. Il peso economico non è misurato. [V sul meccanismo, I sull'effetto]
- **Necessità ridotta con i modelli recenti.** Anthropic definì essenziali i reset con Sonnet 4.5, ma li ha tolti con Opus 4.5 lasciando fare alla compattazione ([harness design](https://www.anthropic.com/engineering/harness-design-long-running-apps)). La documentazione attuale dice che esaurire il contesto è raro, ma consiglia ancora `/clear` tra attività ([best practice](https://code.claude.com/docs/en/best-practices)).

### context-reload

`SessionStart` scatta anche per `clear` e `compact` ([hook](https://code.claude.com/docs/en/hooks#sessionstart)), e l'hook proposto non ha restrizioni. La premessa della skill (`SKILL.md:16`) è quindi errata quando l'hook è attivo. Ristampare la tabella "verbatim" aggiunge una seconda copia nel contesto. Resta utile solo se gli hook sono disattivati.

## Rispetto alle best practice

| Raccomandazione | Progetto |
|---|---|
| Contesto minimo e caricato al bisogno ([context engineering](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents)) | Allineato, tranne la lunghezza della retrospettiva |
| `SKILL.md` sotto 500 righe ([skill](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices)) | Rispettato: 310 righe al massimo |
| Valutazioni e baseline **prima** di scrivere la skill, almeno tre (stessa fonte) | Mancano |
| Controllo eseguibile o revisore separato ([best practice](https://code.claude.com/docs/en/best-practices)) | Manca: chi lavora spunta la propria voce |
| Elenco attività in JSON, meno esposto a modifiche improprie ([harness](https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents)) | Usa Markdown |
| Strumenti nativi: `/usage`, `/context`, `/doctor`, `/skill-doctor`, `/goal` | Non citati; coprono parte del lavoro |

## Repository simili

| Progetto | Differenza principale | Misure |
|---|---|---|
| [rtk](https://github.com/rtk-ai/rtk) | Filtra l'output con un hook automatico | Dichiara fino al 90% in meno di output e precisa che non equivale al costo. Il test indipendente non trova risparmi |
| [context-mode](https://github.com/mksglu/context-mode) | Elabora i dati fuori dal contesto e restituisce la risposta | Dichiara il 99,4% di byte in meno (mediana, 36 casi). Per il Gateway, prodotto distinto, dichiara -37,6% di costo su sole 3 coppie |
| [snarktank/ralph](https://github.com/snarktank/ralph) | Sessioni nuove, `prd.json`, controlli di qualità richiesti nel prompt | Nessuna trovata nel README |
| [ralph-claude-code](https://github.com/frankbria/ralph-claude-code) | Aggiunge timeout, limiti di token, interruttore per stallo e sandbox | Nessuna misura di risparmio individuata |
| [ralph-loop](https://github.com/anthropics/claude-plugins-official/tree/HEAD/plugins/ralph-loop) | Ripete il prompt nella **stessa** sessione: non isola il contesto | Non valutate |
| [agent-retro](https://github.com/giannimassi/agent-retro) | Estrae i dati dal transcript con uno script e attribuisce i token | Nessuna prova di beneficio individuata |

**Dove context-economy è migliore:** `run-plan-chain.sh` si ferma se Claude fallisce o non spunta la voce. [`ralph.sh`](https://github.com/snarktank/ralph/blob/HEAD/ralph.sh) ignora gli errori con `|| true` e usa sempre `--dangerously-skip-permissions`.

**Dove è indietro:** estrazione deterministica dei dati, limiti di tempo e spesa, misure.

## Evidenze pubblicate

**A favore**

- Le prestazioni calano al crescere del contesto: [Lost in the Middle](https://arxiv.org/abs/2307.03172), [NoLiMa](https://arxiv.org/abs/2502.05167), [Context Rot](https://www.trychroma.com/research/context-rot). Sono però test su modelli precedenti e per lo più di recupero, non cicli di sviluppo.
- Nascondere i vecchi output dimezza il costo rispetto all'agente senza gestione del contesto, con una resa pari o talvolta superiore al riassunto ([The Complexity Trap](https://arxiv.org/abs/2508.21433)). Riguarda SWE-agent, non Claude Code.
- Skill curate alzano il successo medio dal 33,9% al 50,5%, e quelle focalizzate battono i pacchetti esaustivi ([SkillsBench](https://arxiv.org/abs/2602.12670)).

**Contro o miste**

- I file di contesto non migliorano in modo significativo il successo e alzano il costo di oltre il 20% ([Evaluating AGENTS.md](https://arxiv.org/abs/2602.11988)). Sostiene lo sfoltimento, non l'aggiunta di regole.
- Uno studio più piccolo, su 124 PR, associa `AGENTS.md` a un tempo mediano inferiore del 28,64% e a un output inferiore del 16,58% ([studio](https://arxiv.org/abs/2601.20404)).
- Le skill generate dal modello stesso danno beneficio nullo o negativo ([SkillsBench v1](https://arxiv.org/html/2602.12670v1)). È un avvertimento per una retrospettiva che genera strumenti, ma non un test di questo caso.
- [ACE](https://arxiv.org/abs/2510.04618) mostra che istruzioni auto-migliorate possono funzionare (+10,6% su agenti), con aggiornamenti incrementali e riscontri dall'esecuzione.

**Non trovato:** un confronto controllato tra sessioni nuove e compattazione in Claude Code con modelli attuali. [?]

## Script `run-plan-chain.sh`

> Analisi della versione nel commit `0690642`. I problemi della tabella sono stati affrontati in seguito; i riferimenti di riga valgono per quella versione.

**Test: 21 controlli su 21 superati, uscita 0.** Usano un finto `claude`; nessuna sessione reale è stata avviata. Ho poi provato altri casi con un finto `claude` in repository temporanei.

| Gravità | Problema | Riferimento | Esito della prova |
|---|---|---|---|
| Alta | Nessuna verifica del lavoro: basta la spunta | `:123` | Voce spuntata senza lavoro: "checklist complete", uscita 0 |
| Alta | L'ultima voce può lasciare file non committati. Il controllo arriva solo prima della sessione successiva | `:73`, `:107`, `:136` | Uscita 0 con file sporchi, anche con `--one-shot` |
| Alta | Nessun limite di tempo, turni o spesa per sessione | `:121` | Verificato nel codice. Esistono `--max-turns` e `--max-budget-usd` ([CLI](https://code.claude.com/docs/en/cli-reference)) |
| Media | La sessione può alzare il tetto nel piano, e il template lo prevede se la lista cresce | `:75`, `:83` | Tetto 1: 13 sessioni avviate, fermate solo dal mio simulatore |
| Media | Riformulare la voce senza spuntarla passa per completamento | `:123` | 3 sessioni sulla stessa voce, poi uscita 3 anziché 7 |
| Media | Un piano con formato inatteso risulta finito | `:53`, `:73` | Con `* [ ]` o `1. [ ]`: zero sessioni, uscita 0 |
| Media | Se il commit iniziale fallisce, il piano resta modificato e il contatore aumentato | `:113-115` | Hook git in errore: uscita 1 senza messaggio dello script |
| Bassa | Due voci identiche danno un falso errore | `:123` | Uscita 7 dopo aver spuntato la prima |
| Bassa | `MANUAL.md` nel testo viene letto come voce manuale | `:80` | Uscita 2 |
| Bassa | Copiando il template intero, la prosa di "Next action" entra nel prompt | `:54-56` | Confermato con `--dry-run` |

**Permessi.** L'impostazione è prudente: nessun bypass predefinito e avvertenza corretta. Però `acceptEdits` non basta per `git commit` e test, e lo script non inoltra `--allowedTools`. Servono regole nelle impostazioni del progetto; altrimenti si è spinti verso `bypassPermissions`.

**Cosa funziona:** arresto su errore, voce non completata, albero sporco in ingresso e voci manuali. I tentativi senza modifiche non vengono conteggiati.

## Raccomandazioni in ordine di priorità

> Stato al 24 dicembre 2026: applicate le raccomandazioni 2-7. La 1 è parziale: `context-report.py` ricava i token dai transcript, ma l'esperimento non è stato eseguito e l'efficacia resta non dimostrata. Le valutazioni e i riferimenti di riga sopra descrivono le skill nel commit `0690642`.

1. **Misurare prima di aggiungere altro**, con l'esperimento qui sotto. Lo script dovrebbe usare `--output-format json` e salvare costo e token per voce.
2. **Rendere sicura la catena:**
   - controllare l'albero git anche dopo ogni sessione;
   - eseguire un comando di verifica scelto dall'utente, fuori dal controllo della sessione;
   - aggiungere timeout e tetto di spesa;
   - fissare il tetto di sessioni all'avvio;
   - rifiutare piani senza voci riconosciute.
3. **Ridurre `context-retrospective` a circa un quarto.** Farla partire solo su richiesta o oltre una soglia, in una sessione nuova, con uno script che estragga dal transcript i comandi più pesanti. Spostare subagent e `codeburn` in file separati.
4. **Correggere la metrica:** partire dall'output realmente ricevuto da Claude, non da quello grezzo, e decidere in base al costo totale per attività riuscita.
5. **Eliminare `context-reload`** e affidarsi all'hook. Le regole di efficienza, se servono, stanno meglio in `CLAUDE.md`.
6. **Preferire flag silenziosi e hook** a nuovi script che Claude deve ricordare.
7. **Fissare la versione di `codeburn`** e chiedere conferma prima di ogni modifica.

## Esperimento proposto

**Domanda:** a parità di qualità, il progetto riduce il costo per attività completata?

- **Attività:** 6 funzionalità reali già concluse, ciascuna divisibile in 3-5 voci e con test automatici nascosti all'agente. Partire sempre dallo stesso commit, in copie separate.
- **Varianti:**
  - A: una sola sessione, compattazione automatica, nessuna skill del progetto;
  - B: stesse voci, sessioni nuove con un ciclo minimo;
  - C: `context-plan` completo;
  - D: C più gli strumenti prodotti da una retrospettiva fatta su **altre** attività. Il costo della retrospettiva va contato a parte.
- **Ripetizioni:** 3 per combinazione, 72 esecuzioni in tutto, in ordine casuale. Stesso modello, effort e versione. Provare prima 2 attività per stimare spesa e variabilità.
- **Metrica principale:** costo totale diviso attività che superano i test.
- **Metriche secondarie:** i quattro tipi di token, turni, durata, interventi umani.

**Lettura dei token**

- Da `claude -p --output-format json` leggere `total_cost_usd`, `usage` e `modelUsage`. Il costo è una stima locale, non la fattura ([costi SDK](https://code.claude.com/docs/en/agent-sdk/cost-tracking)).
- Sommare tutte le sessioni della catena. Tenere separati `input_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens` e `output_tokens`: hanno prezzi diversi.
- Se si leggono i transcript JSONL, contare una sola volta ogni ID di messaggio.
- Includere i subagent. In alternativa, [OpenTelemetry](https://code.claude.com/docs/en/monitoring-usage) separa `claude_code.token.usage` per tipo, skill e origine.

**Decisione, da fissare prima.** Confrontare le mediane delle differenze per attività, non i totali. Tenere una componente solo se riduce il costo di almeno il 15% senza peggiorare i test superati. B contro A misura le sessioni nuove, C contro B il valore della skill, D contro C quello degli strumenti. Con 6 attività il risultato è indicativo, non definitivo. Il punto di pareggio della retrospettiva è il suo costo diviso il risparmio medio per ciclo.

## Limiti della ricerca

- Nessuna sessione `claude` reale: non ho misurato risparmi, cache o qualità del progetto.
- Le stime in token e il calcolo di pareggio sono miei e solo indicativi.
- Dei paper ho letto soprattutto gli abstract; di "Evaluating AGENTS.md" anche parti del testo.
- Dei repository ho letto i README e, per `snarktank/ralph`, anche `ralph.sh`. Non ho eseguito codice di terzi né replicato i loro benchmark.
- Il test JetBrains riguarda un hook generico, Sonnet 5 e SkillsBench. Script mirati a un progetto potrebbero andare meglio, o peggio.
- La documentazione è quella online alla data della ricerca e può cambiare.
