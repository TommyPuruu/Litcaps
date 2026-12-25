import IOKit.hid
import SwiftUI

struct Tasto: Identifiable {
    let riga: Int, colonna: Int, scritta: String, x: Double, largo: Double
    var id: Int { riga * 14 + colonna }
}

/// Disposizione della SK61 con le scritte della tastiera italiana del Mac.
let tasti: [Tasto] = {
    let righe: [[(Int, String, Double)]] = [
        [(0,"esc",1),(1,"1",1),(2,"2",1),(3,"3",1),(4,"4",1),(5,"5",1),(6,"6",1),(7,"7",1),(8,"8",1),(9,"9",1),(10,"0",1),(11,"'",1),(12,"ì",1),(13,"⌫",2)],
        [(0,"⇥",1.5),(1,"Q",1),(2,"W",1),(3,"E",1),(4,"R",1),(5,"T",1),(6,"Y",1),(7,"U",1),(8,"I",1),(9,"O",1),(10,"P",1),(11,"è",1),(12,"+",1),(13,"ù",1.5)],
        [(0,"⇪",1.75),(1,"A",1),(2,"S",1),(3,"D",1),(4,"F",1),(5,"G",1),(6,"H",1),(7,"J",1),(8,"K",1),(9,"L",1),(10,"ò",1),(11,"à",1),(12,"↩",2.25)],
        [(0,"⇧",2.25),(1,"Z",1),(2,"X",1),(3,"C",1),(4,"V",1),(5,"B",1),(6,"N",1),(7,"M",1),(8,",",1),(9,".",1),(10,"-",1),(12,"⇧",2.75)],
        [(0,"⌃",1.25),(1,"⌥",1.25),(2,"⌘",1.25),(5,"",6.25),(9,"⌘",1.25),(10,"⌥",1.25),(11,"⌃",1.25),(12,"fn",1.25)]]
    return righe.enumerated().flatMap { r, riga -> [Tasto] in
        var x = 0.0
        return riga.map { c, s, l in defer { x += l }; return Tasto(riga: r, colonna: c, scritta: s, x: x, largo: l) }
    }
}()

@MainActor final class Modello: ObservableObject {
    enum Stato: Equatable { case cerco, assente, recupero, vecchia(String), pronta(String) }
    @Published var stato: Stato = .cerco
    @Published var imp = Impostazioni() { didSet { if imp != oldValue { mostra(); if !carico { impDaInviare = true; invia() } } } }
    @Published var colori = Array(repeating: Array(repeating: RGB(), count: 14), count: 5) { didSet { mostra() } }
    /// Tasti che tengono il loro colore qualunque sia l'effetto: per ogni riga, un bit per colonna.
    @Published var fissi = Modello.nessuno { didSet { if fissi != oldValue { mostra(); if !carico { fissiDaInviare = true; invia() } } } }
    nonisolated static let nessuno = [UInt16](repeating: 0, count: 5)
    private func mostra() { anteprima.imposta(imp, colori, fissi); anima() }
    let anteprima = Anteprima()
    /// Per ogni tema, i colori veri dei 61 tasti in un istante dell'effetto.
    let miniature: [String: [Luce]]
    /// Temi creati dall'utente e quello in corso di modifica, con lo stato a cui tornare se si annulla.
    @Published var temiMiei: [TemaPersonale] = []
    struct Ritratto { let tema: TemaPersonale, luci: [Luce] }
    @Published var ritratti: [UUID: Ritratto] = [:]
    struct Bozza { let id: UUID?; var nome: String; let imp: Impostazioni, colori: [[RGB]], fissi: [UInt16] }
    @Published var bozza: Bozza?
    @Published var daEliminare: TemaPersonale?
    @Published var erroreTemi: String?
    let archivio: ArchivioTemi
    /// Aggiornamento del firmware (Firmware.swift); nil = finestra chiusa.
    @Published var faseFirmware: FaseFirmware?
    var caricatore: Process?, annullato = false, attivita: NSObjectProtocol?
    /// Con il pennello attivo, clic e trascinamento sul disegno colorano i tasti.
    var pennello: Bool { scheda == .temi ? bozza != nil : scheda == .luci && ((1...2).contains(imp.modo) || scegliFissi) }
    @Published var scegliFissi = false
    /// Cosa fa il pennello: con "Colori dei tasti" si può solo colorare, con gli effetti animati solo fissare.
    enum Azione { case colora, fissa, libera }
    @Published var azione: Azione = .colora
    var azioni: [Azione] { imp.modo == 1 || !conFissi ? [.colora] : imp.modo == 2 ? [.colora, .fissa, .libera] : [.fissa, .libera] }
    var azioneVera: Azione { azioni.contains(azione) ? azione : azioni[0] }
    /// I tasti fissi e gli effetti da qui in poi ci sono dal firmware 4.4.
    nonisolated static let equalizzatore: UInt8 = 12
    var conFissi: Bool { versioneTastiera.map { $0.compare("4.4", options: .numeric) != .orderedAscending } ?? true }
    /// Gli effetti di scrittura dai fuochi d'artificio in poi ci sono dal firmware 4.5.
    nonisolated static let fuochi: UInt8 = 8
    var conFuochi: Bool { versioneTastiera.map { $0.compare("4.5", options: .numeric) != .orderedAscending } ?? true }
    /// Le barre alte dell'equalizzatore ci sono dal firmware 4.6.
    var conBarreAlte: Bool { versioneTastiera.map { $0.compare("4.6", options: .numeric) != .orderedAscending } ?? true }
    /// Tasti personalizzati (0 = normale), come in remap.c.
    @Published private(set) var mappa = Array(repeating: Array(repeating: UInt16(0), count: 14), count: 5)
    @Published var daCambiare: Int?
    @Published var nuovo = ""
    /// Configurazioni dei tasti (Configurazioni.swift).
    @Published var tastiSalvati: [TastiSalvati] = []
    @Published var tastiDaEliminare: TastiSalvati?
    @Published var mostraOriginali = false
    @Published var chiediOriginali = false
    let archivioTasti: Archivio<TastiSalvati>
    /// Modifica che aspetta i due Shift premuti sulla SK61.
    struct Attesa: Equatable { var id: Int?, da: UUID?; let mappa: [[UInt16]]; var opzioni: [UInt8]?; let fine: Date }
    @Published private(set) var attesa: Attesa?
    @Published var scheda: Scheda? = .temi
    @Published var colore = Color(RGB(r: 150, g: 0, b: 255))
    @Published var chiedi = false
    /// `fine` è nil finché il tasto resta premuto.
    struct Pressione { let tasto: Tasto, codice: UInt16, inizio: Date; var fine: Date? }
    @Published private(set) var pressioni: [Pressione] = []
    @Published private(set) var animando = false
    @Published var bloccoAttivo = false
    private var fermaAnimazione: DispatchWorkItem?
    private var ascolto: Ascolto?

    let coda = DispatchQueue(label: "litcaps.canale")
    private var canale: Canale?
    private var carico = false, impDaInviare = false, fissiDaInviare = false, righeDaInviare: Set<Int> = [], inCorso = false
    private let simulatore: String?
    private var arrivi: IOHIDManager?, prossimo: DispatchWorkItem?, tentativi = 0

    init(simulatore: String? = nil, cerca: Bool = true, archivio: ArchivioTemi? = nil) {
        self.simulatore = simulatore
        // Le prove non toccano mai i temi veri
        let vero = simulatore == nil && cerca
        self.archivio = archivio ?? (vero ? .accanto("Temi Litcaps.json") : .prova())
        archivioTasti = vero ? .accanto("Tasti Litcaps.json") : .prova()
        temiMiei = self.archivio.leggi(); tastiSalvati = archivioTasti.leggi()
        let t0 = Date(); miniature = anteprima.miniature(); ritrai(); if argomenti.contains("--tempi") { print("miniature ms", Int(Date().timeIntervalSince(t0) * 1000)) }
        guard cerca else { return }
        ascolto = Ascolto(self)
        bloccoAttivo = NSEvent.modifierFlags.contains(.capsLock)
        controlla()
        guard simulatore == nil else { return }
        // Niente controlli a intervalli: è macOS ad avvisare quando la tastiera arriva o se ne va
        let g = IOHIDManagerCreate(kCFAllocatorDefault, 0), io = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerSetDeviceMatchingMultiple(g, [
            [kIOHIDVendorIDKey: 0x1209, kIOHIDProductIDKey: 0x6159, kIOHIDPrimaryUsagePageKey: 0xFF60, kIOHIDPrimaryUsageKey: 0x61],
            [kIOHIDVendorIDKey: 0x1EA7, kIOHIDProductIDKey: 0x0905]] as CFArray)
        let avviso: IOHIDDeviceCallback = { c, _, _, _ in
            guard let c else { return }
            let m = Unmanaged<Modello>.fromOpaque(c).takeUnretainedValue() // il modello vive quanto l'app
            MainActor.assumeIsolated { m.tentativi = 3; m.ricontrolla(tra: 0.3) }
        }
        IOHIDManagerRegisterDeviceMatchingCallback(g, avviso, io); IOHIDManagerRegisterDeviceRemovalCallback(g, avviso, io)
        IOHIDManagerScheduleWithRunLoop(g, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        arrivi = g
    }

    var pronta: Bool { if case .pronta = stato { return true }; return false }

    private func ricontrolla(tra s: Double) {
        prossimo?.cancel()
        let p = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.controlla() } }
        prossimo = p; DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: p)
    }
    /// Collega la tastiera, oppure verifica che risponda ancora.
    func controlla() {
        guard caricatore == nil else { return }
        if inCorso { ricontrolla(tra: 0.3); return }
        inCorso = true
        let attuale = canale, sim = simulatore
        coda.async {
            let esito: Result<(Canale, String, Impostazioni?, [[RGB]]?, [[UInt16]]?, [UInt16]), Error> = Result {
                if let c = attuale { return (c, try c.versione(), nil, nil, nil, []) }
                let c = Canale(t: try sim.map { try TastieraFinta($0) } ?? TastieraUSB())
                let v = try c.versione()
                guard v.compare("4.2", options: .numeric) != .orderedAscending else { throw Errore.vecchia(v) }
                return (c, v, try c.leggi(), try c.leggiTasti(), try c.leggiMappa(),
                        v.compare("4.4", options: .numeric) == .orderedAscending ? Self.nessuno : try c.leggiFissi())
            }
            Task { @MainActor in
                self.inCorso = false
                switch esito {
                case .success(let (c, v, i, k, p, f)):
                    if let p { self.mappa = p }
                    if let i, let k { self.carico = true; self.imp = i; self.colori = k; self.fissi = f; self.carico = false
                        self.impDaInviare = false; self.fissiDaInviare = false; self.righeDaInviare = [] }
                    self.canale = c; self.metti(.pronta(v)); self.invia()
                case .failure(let e):
                    self.canale = nil
                    if case Errore.vecchia(let v) = e { self.metti(.vecchia(v)) } else { self.metti(sim == nil && inRecupero() ? .recupero : .assente) }
                    // Appena collegata può non rispondere subito: pochi tentativi, poi si aspetta il prossimo avviso
                    if self.stato == .assente, self.tentativi > 0 { self.tentativi -= 1; self.ricontrolla(tra: 1) }
                }
            }
        }
    }
    /// Lascia libera la tastiera per il caricatore.
    func lasciaCanale() { canale = nil }
    func attesaAnnullata() { attesa = nil }
    private func metti(_ s: Stato) { if stato != s { stato = s } }

    /// Invia solo l'ultima versione di ciò che è cambiato: trascinare un cursore non intasa la tastiera.
    private func invia() {
        guard let c = canale, !inCorso, caricatore == nil, impDaInviare || fissiDaInviare || !righeDaInviare.isEmpty else { return }
        inCorso = true
        let i = impDaInviare ? imp : nil, righe = righeDaInviare.map { ($0, colori[$0]) }, f = fissiDaInviare && conFissi ? fissi : nil
        impDaInviare = false; fissiDaInviare = false; righeDaInviare = []
        coda.async {
            var bene = true
            do {
                if let i { try c.scrivi(i) }
                for (r, k) in righe { try c.scriviRiga(r, k) }
                if let f { try c.scriviFissi(f) }
            } catch { bene = false }
            let esito = bene
            Task { @MainActor in
                self.inCorso = false
                if esito { self.invia() } else { self.canale = nil; self.metti(.assente); self.ricontrolla(tra: 1) }
            }
        }
    }

    func metti(_ nuovi: [[RGB]]) {
        for r in 0..<5 where colori[r] != nuovi[r] { colori[r] = nuovi[r]; righeDaInviare.insert(r) }
        invia()
    }
    func fisso(_ id: Int) -> Bool { fissi[id / 14] & (1 << UInt16(id % 14)) != 0 }
    func pennella(_ quali: Set<Int>) {
        switch azioneVera {
        case .colora: colora(colore.rgb, quali)
        case .fissa:
            var f = fissi; for id in quali { f[id / 14] |= 1 << UInt16(id % 14) }
            stendi(colore.rgb, quali); fissi = f; invia()
        case .libera: var f = fissi; for id in quali { f[id / 14] &= ~(1 << UInt16(id % 14)) }; fissi = f
        }
    }
    private func stendi(_ c: RGB, _ quali: Set<Int>) {
        for id in quali where colori[id / 14][id % 14] != c { colori[id / 14][id % 14] = c; righeDaInviare.insert(id / 14) }
    }
    func colora(_ c: RGB, _ quali: Set<Int>) {
        stendi(c, quali)
        if imp.modo != 1 && imp.modo != 2 { imp.modo = 1 }
        invia()
    }
    // MARK: Tasti personalizzati
    func scritta(_ t: Tasto) -> String {
        if originali { return t.scritta }
        if imp.frecce != 0 {
            if t.riga == 4, let f = [9: "←", 10: "↓", 11: "→"][t.colonna] { return f }
            if t.riga == 3, t.colonna == (imp.frecce == 1 ? 12 : 10) { return "↑" }
        }
        let k = mappa[t.riga][t.colonna]
        return k == 0 ? t.scritta : Caratteri.scritta(k)
    }
    /// Per un tasto personalizzato: il carattere con Shift, da mostrare sopra a quello normale.
    func sopra(_ t: Tasto) -> String? {
        let k = originali ? 0 : mappa[t.riga][t.colonna]
        return k != 0 && scritta(t) == Caratteri.scritta(k) ? Caratteri.conShift(k) : nil
    }
    func assegna(_ codice: UInt16, _ id: Int) {
        var n = mappa; n[id / 14][id % 14] = codice
        attesa = Attesa(id: id, mappa: n, fine: Date().addingTimeInterval(30)); provaAssegna()
    }
    func applica(mappa n: [[UInt16]], frecce: UInt8, filaInAlto: UInt8, da: UUID? = nil) {
        attesa = Attesa(da: da, mappa: n, opzioni: [frecce, filaInAlto], fine: Date().addingTimeInterval(30)); provaAssegna()
    }
    func annullaAttesa() { attesa = nil }
    private func provaAssegna() {
        guard let a = attesa, let c = canale, Date() < a.fine else { attesa = nil; return }
        // Prima le righe che aggiungono qualcosa: finché mancano gli Shift la tastiera le rifiuta e non cambia niente
        let ora = mappa, righe = (0..<5).filter { a.mappa[$0] != ora[$0] }
        func aggiunge(_ r: Int) -> Bool { zip(a.mappa[r], ora[r]).contains { $0 != 0 && $0 != $1 } }
        let ordine = righe.filter(aggiunge) + righe.filter { !aggiunge($0) }
        coda.async {
            var scritte: [Int] = []
            let esito = Result { for r in ordine { guard try c.scriviMappa(r, a.mappa[r]) else { return false }; scritte.append(r) }; return true }
            let fatte = scritte
            Task { @MainActor in
                for r in fatte { self.mappa[r] = a.mappa[r] }
                guard self.attesa == a else { return }
                switch esito {
                case .success(true):
                    self.attesa = nil; self.nuovo = ""; self.mostraOriginali = false
                    if let o = a.opzioni { var i = self.imp; i.frecce = o[0]; i.filaInAlto = o[1]; self.imp = i }
                case .success(false): DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { MainActor.assumeIsolated { if self.attesa == a { self.provaAssegna() } } }
                case .failure: self.attesa = nil; self.canale = nil; self.metti(.assente); self.ricontrolla(tra: 1) // al ricollegamento si rilegge tutto
                }
            }
        }
    }

    func provaAvvio() {
        fx_play_startup(Anteprima.ms(Date())); anima()
        guard let c = canale else { return }
        coda.async { try? c.provaAvvio() }
    }
    /// Clic del mouse su un tasto disegnato.
    func premi(_ t: Tasto) { aggiungi(Pressione(tasto: t, codice: .max, inizio: Date(), fine: Date())) }

    /// Tasto vero, con il codice di macOS (o 1000 + colonna per quelli multimediali).
    func premi(_ codice: UInt16, modificatori: NSEvent.ModifierFlags = []) {
        guard let (r, c) = codice >= 1000 ? (0, Int(codice) - 1000) : posizione(codice, modificatori),
              let t = tasti.first(where: { $0.riga == r && $0.colonna == c }),
              !pressioni.contains(where: { $0.codice == codice && $0.fine == nil }) else { return }
        aggiungi(Pressione(tasto: t, codice: codice, inizio: Date(), fine: nil))
    }
    /// Quale tasto della SK61 ha prodotto questo codice, contando personalizzazioni e frecce.
    private func posizione(_ codice: UInt16, _ mod: NSEvent.ModifierFlags) -> (Int, Int)? {
        if codice == 126, imp.frecce == 1 { return (3, 12) }
        var trovato: (Int, Int)?
        for r in 0..<5 { for c in 0..<14 {
            let k = mappa[r][c]
            guard k != 0, Caratteri.mac[UInt8(k & 0xFF)] == codice else { continue }
            if k >> 8 == 0 { trovato = trovato ?? (r, c) }
            else if mod.contains(.shift) == (k & 0x200 != 0), mod.contains(.option) == (k & 0x400 != 0) { return (r, c) }
        } }
        // Se il tasto originale scrive ancora quel carattere non si può distinguere: vince l'originale
        if let p = Ascolto.posizioni[codice], trovato == nil || mappa[p.0][p.1] == 0 { return p }
        return trovato
    }
    func rilascia(_ codice: UInt16) {
        for i in pressioni.indices where pressioni[i].codice == codice && pressioni[i].fine == nil { pressioni[i].fine = Date() }
        anima()
    }
    func rilasciaTutto() {
        for i in pressioni.indices where pressioni[i].fine == nil { pressioni[i].fine = Date() }
        anima()
    }
    private func aggiungi(_ p: Pressione) {
        let ora = Date()
        pressioni = pressioni.filter { $0.fine.map { ora.timeIntervalSince($0) < 0.3 } ?? true } + [p]
        fx_press(UInt8(p.tasto.riga), UInt8(p.tasto.colonna))
        anima()
    }
    var righePremute: [UInt16] {
        var r = [UInt16](repeating: 0, count: 5)
        for p in pressioni where p.fine == nil { r[p.tasto.riga] |= 1 << UInt16(p.tasto.colonna) }
        return r
    }
    /// Premuto adesso, o rilasciato da così poco che altrimenti non si vedrebbe.
    func premuto(_ t: Tasto, _ ora: Date) -> Bool {
        pressioni.contains { $0.tasto.id == t.id && ($0.fine == nil || ora.timeIntervalSince($0.inizio) < 0.12) }
    }
    /// Tiene acceso il disegno animato finché serve, poi lo ferma per non consumare.
    private func anima() {
        if !animando { animando = true }
        fermaAnimazione?.cancel()
        let f = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if fx_busy() || self.pressioni.contains(where: { $0.fine == nil }) { self.anima() } else { self.pressioni = []; self.animando = false }
            }
        }
        fermaAnimazione = f; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: f)
    }
    /// Solo per le prove: cosa c'è davvero nella tastiera.
    func canaleProva(_ f: (Canale) -> Void) { if let c = canale { coda.sync { f(c) } } }
    func rileggiPerProva() -> (Impostazioni, [[RGB]])? {
        guard let c = canale else { return nil }
        return coda.sync { (try? c.leggi()).flatMap { i in (try? c.leggiTasti()).map { (i, $0) } } }
    }
    func iniziali() {
        let nuovi = Impostazioni()
        imp = nuovi; for r in 0..<5 { colori[r] = Array(repeating: RGB(), count: 14); righeDaInviare.insert(r) }
        fissi = Self.nessuno; bozza = nil; tastiOriginali(); invia()
    }
}

/// Un colore a schermo, da 0 a 1.
struct Luce: Equatable {
    var r = 0.0, g = 0.0, b = 0.0
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    /// Colore di un LED a luminosità alta, come lo vede l'occhio (vedi Anteprima.luce).
    init(schermo c: RGB) {
        let l = Luce(Double(c.r), Double(c.g), Double(c.b)).per(220.0 / 65025)
        self = l.massimo > 0 ? l.per(pow(l.massimo, 0.42) / l.massimo) : l
    }
    var massimo: Double { max(r, g, b) }
    func per(_ k: Double) -> Luce { Luce(r * k, g * k, b * k) }
    func verso(_ o: Luce, _ k: Double) -> Luce { Luce(r + (o.r - r) * k, g + (o.g - g) * k, b + (o.b - b) * k) }
}

/// Anteprima: fa girare effects.c, lo stesso file del firmware, con i tasti ricevuti da macOS.
@MainActor final class Anteprima {
    private var ultimo = 0.0
    init() { settings_defaults() }

    func imposta(_ i: Impostazioni, _ colori: [[RGB]], _ fissi: [UInt16] = Modello.nessuno) {
        i.byte.withUnsafeBytes { UnsafeMutableRawPointer(settings_raw()!).copyMemory(from: $0.baseAddress!, byteCount: MemoryLayout<settings_t>.size) }
        settings_sanitize()
        let c = colori.flatMap { $0.flatMap { [$0.r, $0.g, $0.b] } }
        c.withUnsafeBytes { UnsafeMutableRawPointer(key_colors_raw()!).copyMemory(from: $0.baseAddress!, byteCount: 5 * 14 * 3) }
        fissi.withUnsafeBytes { UnsafeMutableRawPointer(key_fixed_raw()!).copyMemory(from: $0.baseAddress!, byteCount: 10) }
    }
    func miniature() -> [String: [Luce]] {
        let bianchi = Array(repeating: Array(repeating: RGB(), count: 14), count: 5)
        return Dictionary(uniqueKeysWithValues: Tema.tutti.map { t in var i = Impostazioni(); t.cambia(&i); return (t.nome, miniatura(i, bianchi, Modello.nessuno)) })
    }
    /// I colori veri dei tasti dopo qualche secondo di effetto. Lascia il motore sulle impostazioni iniziali.
    func miniatura(_ imp: Impostazioni, _ colori: [[RGB]], _ fissi: [UInt16]) -> [Luce] {
        if (1...2).contains(imp.modo) { return tasti.map { Luce(schermo: colori[$0.riga][$0.colonna]) } }
        var i = imp; i.luminosita = 220; i.luminositaEffetti = 255; i.avvio = 0
        imposta(i, colori, fissi)
        let fermi = [UInt16](repeating: 0, count: 5), solo = i.modo == 0
        for n in 0..<420 {
            if solo, n == 402 { fx_press(2, 6) }
            fermi.withUnsafeBufferPointer { fx_frame(UInt32(n * 16), $0.baseAddress!, true, false) }
            // Il fuoco cresce a ogni disegno; agli altri basta l'ultimo
            if n == 419 || i.modo == 9 && n >= 300 { for r in 0..<5 { fx_render_row(UInt8(r)) } }
        }
        defer { settings_defaults() }
        return tasti.map(luce)
    }
    // Scritte bianche o nere: il passaggio dura un attimo e ha un margine, così non lampeggia a metà.
    private var scritte: [Int: (nera: Bool, da: Double, inizio: Date)] = [:]
    /// 0 = scritta bianca, 1 = nera.
    func nero(_ id: Int, _ chiaro: Double, _ ora: Date) -> Double {
        guard let s = scritte[id] else { scritte[id] = (chiaro > 0.5, chiaro > 0.5 ? 1 : 0, .distantPast); return chiaro > 0.5 ? 1 : 0 }
        let t = min(1, max(0, ora.timeIntervalSince(s.inizio) / 0.4)), k = t * t * (3 - 2 * t)
        let adesso = s.da + ((s.nera ? 1 : 0) - s.da) * k
        let vuole = s.nera ? chiaro > 0.44 : chiaro > 0.56
        if vuole != s.nera { scritte[id] = (vuole, adesso, ora) }
        return adesso
    }
    static func ms(_ d: Date) -> UInt32 { UInt32(truncatingIfNeeded: Int(d.timeIntervalSinceReferenceDate * 1000)) }

    /// Recupera i passi da 16 ms trascorsi dall'ultimo disegno.
    func avanza(_ ora: Date, _ righe: [UInt16]) {
        let t = ora.timeIntervalSinceReferenceDate
        let passi = max(1, min(8, Int((t - ultimo) / 0.016)))
        ultimo = passi == 8 ? t : max(t - 0.016, ultimo + Double(passi) * 0.016)
        for n in 0..<passi { righe.withUnsafeBufferPointer { fx_frame(Self.ms(ora) &- UInt32((passi - 1 - n) * 16), $0.baseAddress!, true, false) } }
        for r in 0..<5 { fx_render_row(UInt8(r)) }
    }
    /// L'occhio vede i LED deboli più chiari di quanto dica il numero: si schiarisce mantenendo la tinta.
    func luce(_ t: Tasto) -> Luce {
        let led = t.riga == 4 && t.colonna == 5 ? 6 : t.colonna + 1
        let l: Luce = withUnsafeBytes(of: &fx_fb) { p in
            let v = p.bindMemory(to: UInt16.self), o = (t.riga * 16 + led) * 3
            return Luce(Double(v[o]) / 65025, Double(v[o + 1]) / 65025, Double(v[o + 2]) / 65025)
        }
        return l.massimo > 0 ? l.per(pow(l.massimo, 0.42) / l.massimo) : l
    }
}
