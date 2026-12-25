import SwiftUI

setvbuf(stdout, nil, _IONBF, 0)
let argomenti = CommandLine.arguments
func valore(_ n: String) -> String? { argomenti.firstIndex(of: n).flatMap { $0 + 1 < argomenti.count ? argomenti[$0 + 1] : nil } }

struct AppLitcaps: App {
    @NSApplicationDelegateAdaptor(Delegato.self) private var delegato
    @StateObject private var m = Modello(simulatore: valore("--simula"))
    var body: some Scene {
        Window("Litcaps", id: "principale") { Finestra(m: m)
            .onAppear { Delegato.modello = m; if argomenti.contains("--demo") { mostraEsempi(m) }; if argomenti.contains("--chiudi") { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { NSApp.windows.first { $0.isVisible }?.performClose(nil) } }; if let s = valore("--scheda").flatMap(Scheda.init(rawValue:)) { m.scheda = s }; if argomenti.contains("--attiva") { NSApp.activate() }; if argomenti.contains("--nascondi") { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { NSApp.hide(nil) } }; if let n = valore("--tema").flatMap(Int.init), Tema.tutti.indices.contains(n) { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { m.applica(Tema.tutti[n]) } }; if argomenti.contains("--prova-finestra") { provaFinestra(m) } } }.windowResizability(.contentSize).windowToolbarStyle(.unified)
            .commands {
                CommandGroup(replacing: .newItem) {}
                CommandGroup(replacing: .sidebar) {}
                CommandMenu("Tastiera") {
                    ForEach(Array(Scheda.allCases.enumerated()), id: \.element) { n, s in
                        Button(s.rawValue) { m.scheda = s }.keyboardShortcut(KeyEquivalent(Character("\(n + 1)")))
                    }
                    Divider()
                    Button("Mostra animazione di avvio") { m.provaAvvio() }.keyboardShortcut("r")
                    Button("Ripristina impostazioni…") { m.chiedi = true }
                    Divider()
                    Button("Aggiorna firmware…") { m.faseFirmware = .scelta }.disabled(m.faseFirmware != nil)
                }
            }
    }
}

if argomenti.contains("--stato") { // legge soltanto la versione della tastiera vera
    do { print("firmware", try Canale(t: TastieraUSB()).versione()) } catch { print("errore", error) }
    exit(0)
}
if argomenti.contains("--prova-vera") { // cambia, rilegge e ripristina le impostazioni della tastiera vera
    do {
        let c = Canale(t: try TastieraUSB()), i0 = try c.leggi(), k0 = try c.leggiTasti(), m0 = try c.leggiMappa()
        print("prima:", i0.byte, "tasti tutti bianchi:", k0.allSatisfy { $0.allSatisfy { $0 == RGB() } })
        var esito = true
        do {
            var i = i0; i.modo = 1; i.avvio = 4; i.frecce = 1; i.luminosita = max(80, i0.luminosita)
            esito = try c.scrivi(i) == i && c.leggi() == i
            var k = k0; for r in 0..<5 { for n in 0..<14 { k[r][n] = RGB(r: UInt8(n * 18), g: UInt8(255 - n * 18), b: UInt8(r * 60)) }; try c.scriviRiga(r, k[r]) }
            esito = try c.leggiTasti() == k && esito
            var m1 = m0; m1[2][1] = 0x0433 // senza i due Shift la tastiera deve rifiutare
            let rifiutato = try !c.scriviMappa(2, m1[2]) && c.leggiMappa() == m0
            print("tasto personalizzato senza Shift rifiutato:", rifiutato); esito = rifiutato && esito
            try c.provaAvvio(); Thread.sleep(forTimeInterval: 4) // comprende un salvataggio
            let t = Date(); for _ in 0..<100 { _ = try c.versione() }
            print("100 richieste in", Int(Date().timeIntervalSince(t) * 1000), "ms")
        } catch { esito = false; print("errore", error) }
        for r in 0..<5 { try c.scriviRiga(r, k0[r]) }
        try c.scrivi(i0)
        let ripristinato = try c.leggi() == i0 && c.leggiTasti() == k0
        print("modifiche rilette uguali:", esito, "| ripristinato:", ripristinato); Thread.sleep(forTimeInterval: 2.5)
        exit(esito && ripristinato ? 0 : 1)
    } catch { print("errore", error); exit(1) }
}
if argomenti.contains("--prova") { MainActor.assumeIsolated { exit(prova()) } }
if let c = valore("--foto") { MainActor.assumeIsolated { foto(c) }; exit(0) }
AppLitcaps.main()
