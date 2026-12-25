import Foundation

/// Combinazioni pronte: cambiano solo luci ed effetti, mai tasti e blocco maiuscole.
struct Tema: Identifiable {
    let nome: String
    var tasti: RGB? = nil // colore di tutti i tasti, se il tema lo decide
    let cambia: (inout Impostazioni) -> Void
    var id: String { nome }
    func attivo(_ i: Impostazioni, _ colori: [[RGB]]) -> Bool {
        var n = i; cambia(&n)
        return n == i && (tasti == nil || colori.joined().allSatisfy { $0 == tasti })
    }

    static let tutti = [
        Tema(nome: "Mac", tasti: RGB()) { $0.modo = 1; $0.scrittura = 0 },
        Tema(nome: "Purple Moon") { $0.modo = 11; $0.dueColori = 1; $0.coloreA = RGB(r: 170, g: 30, b: 255); $0.coloreB = RGB(r: 50, g: 0, b: 190); $0.velocita = 60; $0.larghezza = 120; $0.scrittura = 2; $0.tipoColore = 0; $0.coloreScrittura = RGB(r: 225, g: 170, b: 255); $0.velocitaScrittura = 100; $0.grandezza = 100; $0.durata = 180; $0.avvio = 3; $0.tipoAvvio = 0; $0.velocitaAvvio = 110 },
        Tema(nome: "Aurora") { $0.modo = 6; $0.dueColori = 1; $0.coloreA = RGB(r: 0, g: 255, b: 110); $0.coloreB = RGB(r: 90, g: 0, b: 255); $0.velocita = 40; $0.larghezza = 170; $0.scrittura = 1; $0.tipoColore = 0; $0.coloreScrittura = RGB(); $0.durata = 170 },
        Tema(nome: "Oceano") { $0.modo = 4; $0.dueColori = 1; $0.coloreA = RGB(r: 0, g: 200, b: 255); $0.coloreB = RGB(r: 0, g: 10, b: 120); $0.direzione = 0; $0.velocita = 50; $0.larghezza = 160; $0.scrittura = 2; $0.tipoColore = 0; $0.coloreScrittura = RGB(); $0.velocitaScrittura = 110; $0.grandezza = 90; $0.durata = 180 },
        Tema(nome: "Camino") { $0.modo = 9; $0.dueColori = 0; $0.velocita = 110; $0.larghezza = 150; $0.scrittura = 3; $0.tipoColore = 0; $0.coloreScrittura = RGB(r: 255, g: 120, b: 0); $0.velocitaScrittura = 50; $0.grandezza = 160; $0.durata = 170 },
        Tema(nome: "Pioggia verde") { $0.modo = 7; $0.dueColori = 1; $0.coloreA = RGB(r: 0, g: 255, b: 40); $0.coloreB = RGB(r: 0, g: 6, b: 0); $0.direzione = 2; $0.velocita = 90; $0.larghezza = 150; $0.scrittura = 1; $0.tipoColore = 0; $0.coloreScrittura = RGB(r: 200, g: 255, b: 200); $0.durata = 150 },
        Tema(nome: "Notte stellata") { $0.modo = 8; $0.dueColori = 1; $0.coloreA = RGB(r: 255, g: 240, b: 200); $0.coloreB = RGB(r: 0, g: 4, b: 40); $0.velocita = 60; $0.larghezza = 90; $0.scrittura = 2; $0.tipoColore = 0; $0.coloreScrittura = RGB(r: 120, g: 160, b: 255); $0.velocitaScrittura = 90; $0.grandezza = 70; $0.durata = 180 },
        Tema(nome: "Festa") { $0.modo = 5; $0.dueColori = 0; $0.direzione = 0; $0.velocita = 120; $0.larghezza = 200; $0.scrittura = 3; $0.tipoColore = 1; $0.velocitaScrittura = 140; $0.grandezza = 80; $0.durata = 150 },
        Tema(nome: "Solo quello che scrivo") { $0.modo = 0; $0.scrittura = 5; $0.tipoColore = 2; $0.velocitaScrittura = 130; $0.grandezza = 110; $0.durata = 170 },
    ]
}
/// Un tema creato dall'utente: il colore di ogni tasto e l'effetto di scrittura del momento.
struct TemaPersonale: Codable, Identifiable, Equatable, Conservabile {
    var id = UUID(), nome: String, impostazioni: [UInt8], tasti: [UInt8]

    init(id: UUID = UUID(), nome: String, _ i: Impostazioni, _ c: [[RGB]]) {
        self.id = id; self.nome = nome; impostazioni = i.byte; tasti = c.flatMap { $0.flatMap { [$0.r, $0.g, $0.b] } }
    }
    var valido: Bool { impostazioni.count >= 29 && tasti.count == 5 * 14 * 3 }
    var colori: [[RGB]] { (0..<5).map { r in (0..<14).map { c in let o = (r * 14 + c) * 3; return RGB(r: tasti[o], g: tasti[o + 1], b: tasti[o + 2]) } } }
    /// Cambia solo luci e scrittura: luminosità, avvio e opzioni dei tasti restano quelle attuali.
    func applicato(a i: Impostazioni) -> Impostazioni {
        let s = Impostazioni(Array(impostazioni + Impostazioni().byte.dropFirst(impostazioni.count))); var n = i
        n.modo = s.modo; n.velocita = s.velocita; n.scrittura = s.scrittura; n.coloreScrittura = s.coloreScrittura
        n.tipoColore = s.tipoColore; n.velocitaScrittura = s.velocitaScrittura; n.grandezza = s.grandezza; n.durata = s.durata
        return n
    }
    func attivo(_ i: Impostazioni, _ c: [[RGB]]) -> Bool { applicato(a: i) == i && colori == c }
}

protocol Conservabile: Codable { var valido: Bool { get } }
typealias ArchivioTemi = Archivio<TemaPersonale>
extension Archivio {
    static func accanto(_ nome: String) -> Self { .init(file: Cartella.dati.appendingPathComponent(nome)) }
    /// File usa e getta per le prove.
    static func prova() -> Self { .init(file: FileManager.default.temporaryDirectory.appendingPathComponent("prova-\(UUID().uuidString).json")) }
}

/// Temi e tasti salvati stanno in file JSON nella cartella dati dell'app (Cartella.swift).
struct Archivio<E: Conservabile> {
    let file: URL
    func leggi() -> [E] {
        guard let d = try? Data(contentsOf: file) else { return [] }
        if let t = try? JSONDecoder().decode([E].self, from: d), t.allSatisfy(\.valido) { return t }
        // Illeggibile: si mette da parte, non si sovrascrive
        try? FileManager.default.moveItem(at: file, to: file.deletingPathExtension().appendingPathExtension("rovinato-\(Int(Date().timeIntervalSince1970)).json"))
        return []
    }
    func scrivi(_ t: [E]) throws { try JSONEncoder().encode(t).write(to: file, options: .atomic) }
}

extension Modello {
    func applica(_ t: Tema) {
        var i = imp; t.cambia(&i); illumina(&i); imp = i
        if let c = t.tasti { metti(Array(repeating: Array(repeating: c, count: 14), count: 5)) }
    }
    func applica(_ t: TemaPersonale) { var i = t.applicato(a: imp); illumina(&i); imp = i; metti(t.colori) }
    private func illumina(_ i: inout Impostazioni) { if i.modo != 0, i.luminosita < 40 { i.luminosita = 80 } }

    // MARK: Creazione
    func nuovoTema() {
        let n = (1...).first { k in !temiMiei.contains { $0.nome == "Tema \(k)" } }!
        bozza = Bozza(id: nil, nome: "Tema \(n)", imp: imp, colori: colori)
        if imp.modo != 1 && imp.modo != 2 { imp.modo = 1 }
        if imp.luminosita < 40 { imp.luminosita = 80 }
    }
    func modificaTema(_ t: TemaPersonale) {
        bozza = Bozza(id: t.id, nome: t.nome, imp: imp, colori: colori); applica(t)
    }
    func annullaTema() { guard let b = bozza else { return }; bozza = nil; imp = b.imp; metti(b.colori) }
    func salvaTema() {
        guard let b = bozza else { return }
        let nome = b.nome.trimmingCharacters(in: .whitespaces); guard !nome.isEmpty else { return }
        let t = TemaPersonale(id: b.id ?? UUID(), nome: nome, imp, colori); var tutti = temiMiei
        if let n = tutti.firstIndex(where: { $0.id == t.id }) { tutti[n] = t } else { tutti.append(t) }
        if conserva(tutti) { bozza = nil }
    }
    func eliminaTema(_ t: TemaPersonale) {
        if bozza?.id == t.id { annullaTema() }
        _ = conserva(temiMiei.filter { $0.id != t.id })
    }
    private func conserva(_ t: [TemaPersonale]) -> Bool {
        do { try archivio.scrivi(t); temiMiei = t; return true } catch { erroreTemi = error.localizedDescription; return false }
    }
}
