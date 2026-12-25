import SwiftUI

/// Prove senza tastiera: `--simula <simulatore> --prova` e `--foto <cartella>`.
@MainActor func prova() -> Int32 {
    var errori: Int32 = 0
    func T(_ ok: Bool, _ n: String) { print(ok ? "  ok  " : "  ERRORE", n); if !ok { errori += 1 } }
    func aspetta(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    _ = NSApplication.shared; setvbuf(stdout, nil, _IONBF, 0)
    guard let s = valore("--simula"), let diretto = try? Canale(t: TastieraFinta(s)) else { print("serve --simula"); return 1 }
    do {
        T(try diretto.versione() == "4.6", "versione letta")
        T(try diretto.leggi() == Impostazioni(), "impostazioni iniziali uguali nell'app e nel firmware")
        var i = Impostazioni(); i.modo = 4; i.luminosita = 200; i.velocita = 7; i.scrittura = 2; i.coloreScrittura = RGB(r: 1, g: 2, b: 3)
        i.coloreBlocco = RGB(r: 250, g: 5, b: 6); i.avvio = 5; i.avvioRisveglio = 1; i.filaInAlto = 2; i.attesaBlocco = 40; i.luminositaEffetti = 17
        i = Impostazioni([4, 200, 7, 5, 1, 2, 3, 250, 5, 6, 6, 1, 2, 40, 17, 1, 11, 12, 13, 14, 15, 16, 3, 33, 2, 44, 55, 66, 77, 2, 88, 89, 90, 1]); T(i.byte.count == 34 && MemoryLayout<settings_t>.size == 34, "34 impostazioni, come nel firmware")
        T(try diretto.scrivi(i) == i && diretto.leggi() == i, "ogni impostazione torna identica")
        var k = try diretto.leggiTasti()
        for r in 0..<5 { for c in 0..<14 { k[r][c] = RGB(r: UInt8(r * 50), g: UInt8(c * 18), b: UInt8(r * c)) }; try diretto.scriviRiga(r, k[r]) }
        T(try diretto.leggiTasti() == k, "70 colori tornano identici")
        var riga = [UInt16](repeating: 0, count: 14); riga[1] = 0x0433
        T(try !diretto.scriviMappa(2, riga) && diretto.leggiMappa()[2][1] == 0, "tasto personalizzato: rifiutato senza i due Shift")
        T(try !diretto.scriviMappa(2, riga) && diretto.scriviMappa(2, riga) && diretto.leggiMappa()[2] == riga, "tasto personalizzato: accettato con i due Shift")
        try diretto.provaAvvio(); try diretto.iniziali(); T(try diretto.leggi() == Impostazioni(), "ritorno alle impostazioni iniziali")
        T((try? diretto.t.scambia([0x04] + Array(repeating: 0, count: 31)))?[0] == 0xFF, "comandi tolti ancora rifiutati")
    } catch { T(false, "comunicazione: \(error)") }
    T(Caratteri.codice("a") == 0x04 && Caratteri.codice("A") == 0x204 && Caratteri.codice("è") == 0x2F && Caratteri.codice("@") == 0x433 && Caratteri.codice("#") == 0x434 && Caratteri.codice("\\") == 0x64 && Caratteri.codice("<") == 0x35, "caratteri della tastiera italiana")
    print("       [ { ~ ` €:", ["[", "{", "~", "`", "€"].map { Caratteri.codice($0).map { String($0, radix: 16) } ?? "no" })
    let m = Modello(simulatore: s); aspetta(1)
    m.assegna(0x0433, 29); aspetta(0.05); let inAttesa = m.attesa != nil; aspetta(1.5)
    T(inAttesa && m.attesa == nil && m.mappa[2][1] == 0x433 && m.scritta(tasti.first { $0.id == 29 }!) == "@", "l'app aspetta gli Shift, poi il tasto A diventa @")
    T(Caratteri.conShift(0x35) == ">" && Caratteri.conShift(0x04) == nil && Caratteri.conShift(0x433) == nil, "assegnando < il tasto ha anche >")
    print("      ", Caratteri.spiegazione(0x35) ?? "-", "|", Caratteri.spiegazione(0x235) ?? "-", "|", Caratteri.spiegazione(0x04) ?? "-", "|", Caratteri.spiegazione(0x433) ?? "-")
    m.assegna(0, 29); aspetta(0.3); T(m.mappa[2][1] == 0, "tasto riportato normale")
    T(m.pronta, "l'app si collega da sola")
    do { // configurazioni dei tasti, con una tastiera finta appena accesa: gli Shift arrivano dopo un po'
        let n = Modello(simulatore: s); aspetta(1); let a = tasti.first { $0.id == 29 }!, uno = tasti.first { $0.id == 1 }!
        var p = Modello.vuota; p[2][1] = 0x35; p[1][2] = 0x64
        let t = TastiSalvati(nome: "Codice", mappa: p, frecce: 1, filaInAlto: 1)
        n.usa(t); aspetta(0.05); T(n.attesa?.da == t.id && n.mappa == Modello.vuota && n.imp.frecce == 0, "configurazione: senza i due Shift non cambia niente")
        aspetta(2); T(n.attesa == nil && n.inUso(t) && n.rileggiPerProva()?.0.frecce == 1, "configurazione: con i due Shift cambia tasti, frecce e fila in alto")
        T(n.salvaTasti(" Codice ") && !n.salvaTasti("  ") && n.archivioTasti.leggi().map(\.nome) == ["Codice"], "configurazione salvata nel file")
        n.scheda = .tasti; n.mostraOriginali = true; T(n.scritta(a) == "A" && n.sopra(a) == nil && n.mappa == p, "tasti originali mostrati senza cambiare la tastiera")
        n.scheda = .temi; T(n.scritta(a) == "<", "nelle altre pagine si vedono quelli veri"); n.scheda = .tasti
        n.tastiOriginali(); aspetta(0.5); T(n.tuttiOriginali && !n.mostraOriginali && n.scritta(uno) == "1", "ritorno ai tasti originali")
        n.canaleProva { c in T((try? c.leggiMappa()) == Modello.vuota && (try? c.leggi())?.frecce == 0, "anche nella tastiera") }
        T(n.salvaTasti("codice") && n.tastiSalvati.count == 1 && n.tastiSalvati[0].mappa == Modello.vuota, "stesso nome: sostituita, non doppia")
        n.eliminaTasti(n.tastiSalvati[0]); T(n.archivioTasti.leggi().isEmpty, "configurazione eliminata")
        var q = Modello.vuota; q[0][0] = 0x0804; T(!TastiSalvati(nome: "x", mappa: q, frecce: 0, filaInAlto: 0).valido && !TastiSalvati(nome: "x", mappa: [], frecce: 0, filaInAlto: 0).valido, "file alterato: comandi e forme strane rifiutati")
    }
    for v in 0...255 { m.imp.luminosita = UInt8(v) }
    m.colora(RGB(r: 9, g: 8, b: 7), [0, 33, 68]); m.imp.filaInAlto = 1; aspetta(1)
    let letto = m.rileggiPerProva()
    T(letto?.0 == m.imp && letto?.1 == m.colori && m.imp.luminosita == 255, "cursore veloce: arriva sempre l'ultimo valore")
    m.iniziali(); aspetta(1); let dopo = m.rileggiPerProva()
    T(dopo?.0 == Impostazioni() && dopo?.1[2][5] == RGB(), "ripristino dall'app")
    T(Color(RGB(r: 12, g: 200, b: 77)).rgb == RGB(r: 12, g: 200, b: 77), "i colori non si alterano nella conversione")
    let ids = Set(Ascolto.posizioni.values.map { $0.0 * 14 + $0.1 })
    T(ids == Set(tasti.map(\.id)), "ogni tasto della SK61 ha il suo codice")
    func evento(_ tipo: NSEvent.EventType, _ k: UInt16, _ f: UInt = 0, _ rip: Bool = false) -> NSEvent {
        NSEvent.keyEvent(with: tipo, location: .zero, modifierFlags: .init(rawValue: f), timestamp: 0, windowNumber: 0, context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: rip, keyCode: k)!
    }
    let inizio = Date(); _ = m.anteprima.nero(999, 0.2, inizio); _ = m.anteprima.nero(999, 0.9, inizio)
    let passi = (0...12).map { m.anteprima.nero(999, 0.9, inizio.addingTimeInterval(Double($0) / 30)) }
    T(passi[0] == 0 && passi[12] > 0.999 && zip(passi, passi.dropFirst()).allSatisfy { $1 >= $0 && $1 - $0 < 0.2 }, "scritte: dal bianco al nero con una transizione")
    _ = m.anteprima.nero(998, 0.55, inizio); T((0..<20).allSatisfy { m.anteprima.nero(998, $0 % 2 == 0 ? 0.47 : 0.53, inizio.addingTimeInterval(Double($0))) == 1 }, "scritte: niente lampeggio vicino alla metà")
    T(m.miniature.count == Tema.tutti.count && m.miniature.values.allSatisfy { $0.count == 61 && $0.contains { $0.massimo > 0.3 } }, "ogni tema ha la sua miniatura")
    do { // temi personali
        m.applica(Tema.tutti[1]); let prima = m.imp, primaC = m.colori
        m.scheda = .temi; m.nuovoTema(); T(m.pennello && m.imp.modo == 1, "nuovo tema: il disegno si colora")
        m.colora(RGB(r: 1, g: 2, b: 3), [0]); m.annullaTema(); T(m.imp == prima && m.colori == primaC && m.temiMiei.isEmpty && !m.pennello, "annullando torna tutto com'era")
        m.nuovoTema(); for t in tasti { m.colora(RGB(r: UInt8(t.id * 3), g: UInt8(255 - t.id), b: UInt8(t.id)), [t.id]) }
        m.bozza?.nome = "Mio"; let miei = m.colori; m.salvaTema(); aspetta(0.5)
        T(m.bozza == nil && m.temiMiei.count == 1 && m.temiMiei[0].attivo(m.imp, m.colori) && m.rileggiPerProva()?.1 == miei, "tema salvato e colori arrivati alla tastiera")
        let riletto = m.archivio.leggi(); T(riletto == m.temiMiei && riletto[0].colori == miei, "tema riletto identico dal file")
        m.imp.frecce = 2; m.applica(Tema.tutti[0]); T(Tema.tutti[0].attivo(m.imp, m.colori) && m.colori[2][3] == RGB(), "il tema Mac torna bianco")
        m.applica(riletto[0]); aspetta(0.5); T(m.colori == miei && m.imp.frecce == 2 && m.rileggiPerProva()?.1 == miei, "tema riapplicato, senza toccare le opzioni dei tasti")
        m.modificaTema(riletto[0]); m.bozza?.nome = "Mio 2"; m.colora(RGB(), [5]); m.salvaTema(); T(m.temiMiei.count == 1 && m.temiMiei[0].nome == "Mio 2" && m.temiMiei[0].colori[0][5] == RGB(), "tema modificato, non duplicato")
        m.modificaTema(m.temiMiei[0]); m.eliminaTema(m.temiMiei[0]); T(m.bozza == nil && m.temiMiei.isEmpty && m.archivio.leggi().isEmpty, "tema eliminato")
        try? Data("rotto".utf8).write(to: m.archivio.file); T(m.archivio.leggi().isEmpty && !FileManager.default.fileExists(atPath: m.archivio.file.path), "file rovinato messo da parte, non sovrascritto")
        let cartella = m.archivio.file.deletingLastPathComponent(), nome = m.archivio.file.deletingPathExtension().lastPathComponent
        for f in (try? FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil)) ?? [] where f.lastPathComponent.hasPrefix(nome) { try? FileManager.default.removeItem(at: f) }
        m.iniziali()
    }
    do { // tasti a colore fisso
        let wasd = [16, 29, 30, 31]; let rosso = RGB(r: 255, g: 0, b: 0)
        m.scheda = .temi; m.personalizza(Tema.tutti[2]); T(m.pennello && m.imp.modo == 6 && m.azioneVera == .fissa && m.bozza?.nome == "Il mio Aurora", "personalizza: parte dal tema pronto")
        m.colore = Color(rosso); for id in wasd { m.pennella([id]) }; aspetta(0.4)
        T(wasd.allSatisfy(m.fisso) && !m.fisso(0) && m.imp.modo == 6, "tasti fissati senza cambiare effetto")
        var visto = false; m.canaleProva { visto = (try? $0.leggiFissi()) == m.fissi && (try? $0.leggiTasti())?[2][1] == rosso }; T(visto, "tasti fissi e colori arrivati alla tastiera")
        var fermi = true, muove = false; let q = tasti.first { $0.id == 5 }!, w = tasti.first { $0.id == 29 }!, prima = m.anteprima.luce(q)
        for _ in 0..<40 { aspetta(0.02); m.anteprima.avanza(Date(), m.righePremute); let l = m.anteprima.luce(w); fermi = fermi && l.r > 0.3 && l.g == 0 && l.b == 0; muove = muove || m.anteprima.luce(q) != prima }
        T(fermi && muove, "nel disegno i tasti fissi restano rossi, gli altri si muovono")
        m.azione = .libera; m.pennella([16]); T(!m.fisso(16) && m.fisso(29), "libera un tasto")
        m.salvaTema(); let t = m.temiMiei[0]; T(m.archivio.leggi().first == t && t.fissi == m.fissi && m.ritratti[t.id]?.luci.count == 61, "tema con tasti fissi salvato, con miniatura")
        m.applica(Tema.tutti[3]); aspetta(0.3); T(m.fissi == Modello.nessuno && !t.attivo(m.imp, m.colori, m.fissi), "un tema pronto toglie i tasti fissi")
        m.applica(t); aspetta(0.4); m.canaleProva { visto = (try? $0.leggiFissi()) == t.fissi && (try? $0.leggi())?.coloreA == Impostazioni(t.impostazioni).coloreA }; T(visto && t.attivo(m.imp, m.colori, m.fissi), "tema riapplicato: effetto, colori e tasti fissi")
        let vecchio = #"[{"id":"\#(UUID().uuidString)","nome":"Vecchio","impostazioni":[1\#(String(repeating: ",9", count: 33))],"tasti":[7\#(String(repeating: ",7", count: 209))]}]"#
        T((try? JSONDecoder().decode([TemaPersonale].self, from: Data(vecchio.utf8)))?.first?.valido == true, "i temi salvati con la 1.0 si aprono ancora")
        m.eliminaTema(t); m.azione = .colora
        let stato = m.stato, imp = m.imp; m.stato = .pronta("4.3"); m.applica(Tema.tutti.first { $0.nome == "Vortici" }!); T(m.faseFirmware == .scelta && m.imp == imp, "firmware vecchio: propone l'aggiornamento invece di sbagliare effetto"); m.faseFirmware = nil; m.stato = stato
    }
    if valore("--caricatore") != nil { // aggiornamento con un caricatore finto: MODO decide come va
        T(FirmwareIncluso.dellApp?.integro == true, "firmware incluso integro")
        func giro(_ modo: String, _ s: Double) -> [FaseFirmware] {
            setenv("MODO", modo, 1); m.faseFirmware = .scelta; m.aggiornaFirmware(); var viste: [FaseFirmware] = []
            let fine = Date().addingTimeInterval(s)
            while Date() < fine { aspetta(0.02); if let f = m.faseFirmware, viste.last != f { viste.append(f) }; if modo == "annulla", viste.count == 1 { m.annullaFirmware() }; if m.faseFirmware?.occupato != true { break } }
            return viste
        }
        let bene = giro("bene", 15)
        T(bene.first == .attesa && bene.contains(.scrittura(0.5)) && bene.last == .fatto, "aggiornamento: attesa, scrittura, verifica, fatto")
        aspetta(0.3); m.imp.luminosita = 99; aspetta(0.5); T(m.pronta && m.rileggiPerProva()?.0.luminosita == 99, "dopo l'aggiornamento l'app comanda di nuovo la tastiera")
        if case .errore(let s) = giro("rifiutato", 5).last { T(s.contains("non è cambiata"), "tasti non premuti: lo dice, tastiera intatta") } else { T(false, "tasti non premuti") }
        if case .errore(let s) = giro("interrotto", 5).last { T(s.contains("riprova"), "scrittura interrotta: invita a riprovare") } else { T(false, "scrittura interrotta") }
        T(giro("annulla", 5).last == .scelta, "annullare prima della scrittura"); m.faseFirmware = nil; aspetta(0.5)
        T(FaseFirmware.scrittura(0.2).delicato && !FaseFirmware.attesa.delicato, "l'app non si chiude durante la scrittura")
        m.iniziali(); aspetta(0.3)
    }
    let a = Ascolto(m), tastoA = tasti.first { $0.scritta == "A" }!, tastoL = tasti.first { $0.scritta == "L" }!
    m.imp.modo = 0; m.imp.scrittura = 1; m.imp.luminositaEffetti = 255; m.imp.luminosita = 0
    T(a.gestisci(evento(.keyDown, 0)), "lettera trattenuta: niente bip"); _ = a.gestisci(evento(.keyDown, 0, 0, true))
    func scorri(_ n: Int) { for _ in 0..<n { aspetta(0.016); m.anteprima.avanza(Date(), m.righePremute) } }
    func blu(_ t: Tasto) -> Double { m.anteprima.luce(t).b }
    scorri(15)
    T(m.pressioni.count == 1 && m.premuto(tastoA, Date()) && blu(tastoA) > 0.99 && blu(tastoL) == 0, "tasto tenuto: resta illuminato, gli altri no")
    _ = a.gestisci(evento(.keyUp, 0)); scorri(12); T(!m.premuto(tastoA, Date()) && blu(tastoA) > 0.05 && blu(tastoA) < 0.98, "rilasciato: sfuma")
    do { // effetti di scrittura nuovi: solo con il firmware che li ha
        let v = m.stato, i = m.imp; m.stato = .pronta("4.4"); T(!m.conFuochi && m.conFissi, "con il firmware 4.4 gli effetti nuovi non si propongono")
        var tema = i; tema.scrittura = 8; let p = TemaPersonale(nome: "x", tema, m.colori, Modello.nessuno); m.applica(p)
        T(m.imp.scrittura != 8 && m.faseFirmware == .scelta, "tema con un effetto nuovo: propone l'aggiornamento"); m.faseFirmware = nil; m.stato = v; m.imp = i; T(m.conFuochi, "con il 4.5 ci sono")
    }
    m.imp.scrittura = 2; m.imp.durata = 220; _ = a.gestisci(evento(.keyDown, 0)); _ = a.gestisci(evento(.keyUp, 0)); var onda = false
    for _ in 0..<60 { scorri(1); if blu(tastoL) > 0.05 { onda = true } }; T(onda, "l'onda parte da A e arriva a L")
    _ = a.gestisci(evento(.flagsChanged, 56, 0x20002)); T(m.premuto(tasti.first { $0.riga == 3 && $0.colonna == 0 }!, Date().addingTimeInterval(1)), "Shift sinistro")
    _ = a.gestisci(evento(.flagsChanged, 56, 0)); T(m.pressioni.allSatisfy { $0.fine != nil }, "Shift rilasciato")
    m.imp.frecce = 1; _ = a.gestisci(evento(.keyDown, 126)); T(m.premuto(tasti.first { $0.id == 54 }!, Date()), "freccia su vista su Shift destro"); m.rilasciaTutto(); m.imp.frecce = 0
    T(!a.gestisci(evento(.keyDown, 12, NSEvent.ModifierFlags.command.rawValue)), "le scorciatoie con command passano"); m.rilasciaTutto()
    scorri(120); aspetta(1); T(!m.animando && m.pressioni.isEmpty, "finiti gli effetti il disegno si ferma e non resta traccia dei tasti")
    print("APP: \(errori) errori"); return errori
}

/// Con la finestra vera: un tasto finto passa da macOS all'app come uno vero.
@MainActor func provaFinestra(_ m: Modello) {
    setvbuf(stdout, nil, _IONBF, 0)
    func invia(_ tipo: NSEvent.EventType) {
        let w = NSApp.windows.first { !($0 is NSPanel) && $0.isVisible }
        NSApp.postEvent(NSEvent.keyEvent(with: tipo, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w?.windowNumber ?? 0, context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)!, atStart: false)
    }
    Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { _ in MainActor.assumeIsolated {
        NSApp.activate(ignoringOtherApps: true); m.applica(Tema.tutti[3]); invia(.keyDown)
        Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in MainActor.assumeIsolated {
            print("finestra vera, tasto A visto:", m.pressioni.contains { $0.tasto.scritta == "A" && $0.fine == nil }, "| effetto in corso:", fx_busy()); invia(.keyUp)
        } }
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { _ in MainActor.assumeIsolated {
            m.scheda = .temi; m.nuovoTema(); m.metti(Array(repeating: Array(repeating: RGB(), count: 14), count: 5)); m.colore = Color(RGB(r: 255, g: 0, b: 130))
        } }
        Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { _ in MainActor.assumeIsolated {
            // trascina il mouse da A a D nel disegno
            guard let w = NSApp.windows.first(where: { !($0 is NSPanel) && $0.isVisible }) else { return }
            for (n, x) in [283.0, 300, 329, 350, 375, 375].enumerated() {
                let tipo: NSEvent.EventType = n == 0 ? .leftMouseDown : n == 5 ? .leftMouseUp : .leftMouseDragged
                NSApp.postEvent(NSEvent.mouseEvent(with: tipo, location: NSPoint(x: x, y: w.frame.height - 213), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: n, clickCount: 1, pressure: 1)!, atStart: false)
            }
        } }
        Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { _ in MainActor.assumeIsolated {
            print("finestra attiva:", NSApp.isActive, "| tasti colorati trascinando:", tasti.filter { m.colori[$0.riga][$0.colonna] != RGB() }.map(\.scritta)); m.annullaTema()
        } }
        Timer.scheduledTimer(withTimeInterval: 9, repeats: false) { _ in MainActor.assumeIsolated { print("rilasciato:", m.pressioni.allSatisfy { $0.fine != nil }); exit(0) } }
    } }
}

/// Disegna la finestra vera, con barra laterale e barra strumenti, in chiaro e in scuro.
@MainActor func foto(_ cartella: String) {
    let app = NSApplication.shared; app.setActivationPolicy(.accessory)
    let m = Modello(cerca: false); m.stato = .pronta("4.6"); m.imp.luminosita = 200; m.imp.luminositaEffetti = 255
    let w = NSWindow(contentViewController: NSHostingController(rootView: Finestra(m: m)))
    w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]; w.toolbarStyle = .unified; w.setFrameOrigin(NSPoint(x: 60, y: 60)); w.orderFrontRegardless()
    func aspetta(_ s: Double) { let f = Date().addingTimeInterval(s); while Date() < f { if let e = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02), inMode: .default, dequeue: true) { app.sendEvent(e) } } }
    func scatta(_ nome: String, _ s: Scheda, scuro: Bool = true, _ prima: () -> Void = {}) {
        w.appearance = NSAppearance(named: scuro ? .darkAqua : .aqua); m.scheda = s; prima(); aspetta(0.9)
        guard let v = w.contentView?.superview, let b = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: b)
        try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: cartella + "/\(nome).png"))
    }
    m.applica(Tema.tutti[1])
    scatta("1", .temi); scatta("2", .luci, scuro: false)
    scatta("3", .luci) { m.imp.modo = 9; m.imp.coloreA = RGB(r: 255, g: 0, b: 0); m.imp.coloreB = RGB(r: 0, g: 0, b: 255) }
    scatta("4", .scrittura, scuro: false) { m.applica(Tema.tutti[1]) }
    scatta("4c", .temi) { m.applica(Tema.tutti.first { $0.nome == "Fiamma viola" }!) }
    scatta("4d", .luci) { m.applica(Tema.tutti[4]); m.imp.larghezza = 6 }
    scatta("4b", .scrittura) { m.imp.scrittura = 8; m.imp.tipoColore = 1 }
    scatta("5", .avvio) { m.imp.tipoAvvio = 2 }
    scatta("6", .tasti, scuro: false) { m.imp.frecce = 0; m.daCambiare = nil }
    scatta("7", .tasti) { m.imp.frecce = 1; m.daCambiare = 29; m.nuovo = "<" }
    m.tastiSalvati = [TastiSalvati(nome: "Normale", mappa: Modello.vuota, frecce: 0, filaInAlto: 0), TastiSalvati(nome: "Programmazione", mappa: Modello.vuota, frecce: 1, filaInAlto: 0)]
    scatta("11", .tasti) { m.daCambiare = nil; m.imp.frecce = 1 }
    scatta("12", .tasti, scuro: false) { m.mostraOriginali = true }; m.mostraOriginali = false
    var striscia = m.colori
    for r in 0..<5 { for c in 0..<14 { striscia[r][c] = RGB(r: UInt8(255 - c * 15), g: UInt8(r * 40), b: UInt8(60 + c * 14)) } }
    var fisso = m.imp; fisso.modo = 1
    m.temiMiei = [TemaPersonale(nome: "Tramonto", fisso, striscia)]
    scatta("8", .temi, scuro: false) { m.applica(m.temiMiei[0]) }
    let miei = m.temiMiei; m.temiMiei = []; scatta("20", .temi) { m.applica(Tema.tutti.first { $0.nome == "Equalizzatore neon" }!) }
    scatta("21", .luci, scuro: false)
    scatta("22", .temi) { m.personalizza(Tema.tutti.first { $0.nome == "Acquerello" }!); m.azione = .fissa; m.colore = Color(RGB(r: 255, g: 0, b: 0)); for i in [16, 29, 30, 31] { m.pennella([i]) } }
    m.annullaTema(); scatta("23", .luci) { m.scegliFissi = true }; m.scegliFissi = false; m.temiMiei = miei
    let prove = NSHostingView(rootView: LazyVGrid(columns: Array(repeating: GridItem(.fixed(230)), count: 3)) { ForEach(Tema.tutti) { t in VStack { Miniatura(luci: m.miniature[t.nome]!); Text(t.nome) } } }.padding().background(.background))
    prove.frame = NSRect(origin: .zero, size: prove.fittingSize); prove.layoutSubtreeIfNeeded()
    if let b = prove.bitmapImageRepForCachingDisplay(in: prove.bounds) { prove.cacheDisplay(in: prove.bounds, to: b); try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: cartella + "/temi.png")) }
    m.faseFirmware = .attesa; scatta("10", .temi) { }
    let foglio = NSHostingView(rootView: HStack { ForEach(0..<4) { n in let f = Modello(cerca: false); let _ = (f.stato = .pronta("4.2"), f.faseFirmware = [FaseFirmware.scelta, .attesa, .scrittura(0.6), .fatto][n]); FoglioFirmware(m: f) } }.background(.background))
    foglio.appearance = NSAppearance(named: .aqua); foglio.frame = NSRect(origin: .zero, size: foglio.fittingSize); foglio.layoutSubtreeIfNeeded()
    if let b = foglio.bitmapImageRepForCachingDisplay(in: foglio.bounds) { foglio.cacheDisplay(in: foglio.bounds, to: b); try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: cartella + "/firmware.png")) }
    m.faseFirmware = nil
    scatta("9", .temi) { m.modificaTema(m.temiMiei[0]) }
}

/// Dati di esempio per le schermate del README (solo con la tastiera simulata, dove nulla viene salvato).
@MainActor func mostraEsempi(_ m: Modello) {
    guard valore("--simula") != nil else { return }
    // Acquerello con W A S D sempre bianchi
    var i = Impostazioni(), f = Modello.nessuno; Tema.tutti.first { $0.nome == "Acquerello" }!.cambia(&i)
    for id in [16, 29, 30, 31] { f[id / 14] |= 1 << UInt16(id % 14) }
    m.imp.luminosita = 215; m.imp.luminositaEffetti = 255
    m.temiMiei = [TemaPersonale(nome: "Giochi", i, Array(repeating: Array(repeating: RGB(), count: 14), count: 5), f)]; m.ritrai()
    if argomenti.contains("--mio") { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { m.applica(m.temiMiei[0]) } }
    m.tastiSalvati = [TastiSalvati(nome: "Tutti i giorni", mappa: Modello.vuota, frecce: 0, filaInAlto: 0), TastiSalvati(nome: "Programmazione", mappa: Modello.vuota, frecce: 1, filaInAlto: 0)]
}
