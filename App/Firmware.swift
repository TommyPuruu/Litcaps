import AppKit
import CryptoKit
import IOKit.hid
import SwiftUI

/// Aggiornamento della tastiera con il solo firmware incluso nell'app: niente internet, niente file da scegliere.
/// La scrittura la fa il caricatore già usato finora (sk61-mac/tool), che aspetta i tre tasti e rilegge i controlli.
struct FirmwareIncluso {
    let versione: String, file: URL, impronta: String, caricatore: URL
    static let dellApp: FirmwareIncluso? = {
        let i = Bundle.main.infoDictionary ?? [:]
        guard let v = i["SK61FirmwareVersion"] as? String, let h = i["SK61FirmwareSHA256"] as? String,
              let f = Bundle.main.url(forResource: "firmware", withExtension: "bin") else { return nil }
        let c = valore("--caricatore").map { URL(fileURLWithPath: $0) } ?? Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/caricatore")
        return .init(versione: v, file: f, impronta: h, caricatore: c)
    }()
    var integro: Bool {
        guard let d = try? Data(contentsOf: file) else { return false }
        return SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() == impronta
    }
}

enum FaseFirmware: Equatable {
    case scelta, attesa, scrittura(Double), verifica, fatto, errore(String)
    var occupato: Bool { switch self { case .attesa, .scrittura, .verifica: true; default: false } }
    /// Da quando inizia la scrittura l'app non si deve chiudere.
    var delicato: Bool { switch self { case .scrittura, .verifica: true; default: false } }
}

/// La tastiera è nel caricatore di fabbrica (Esc all'accensione o aggiornamento interrotto)?
func inRecupero() -> Bool {
    let g = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    IOHIDManagerSetDeviceMatching(g, [kIOHIDVendorIDKey: 0x1EA7, kIOHIDProductIDKey: 0x0905] as CFDictionary)
    return !((IOHIDManagerCopyDevices(g) as? Set<IOHIDDevice>) ?? []).isEmpty
}

extension Modello {
    var versioneTastiera: String? { switch stato { case .pronta(let v), .vecchia(let v): v; default: nil } }
    var aggiornabile: Bool {
        guard let f = FirmwareIncluso.dellApp else { return false }
        if stato == .recupero { return true }
        return versioneTastiera.map { $0.compare(f.versione, options: .numeric) == .orderedAscending } ?? false
    }

    func aggiornaFirmware() {
        guard faseFirmware?.occupato != true, let f = FirmwareIncluso.dellApp else { return }
        guard f.integro else { faseFirmware = .errore("Il firmware incluso nell'app è danneggiato. La tastiera non è stata toccata."); return }
        let p = Process(), err = Pipe()
        p.executableURL = f.caricatore; p.arguments = ["flash", f.file.path, "--timeout-ms", "10000"]
        p.standardError = err; p.standardOutput = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        bozza = nil; attesaAnnullata(); caricatore = p; faseFirmware = .attesa
        lasciaCanale()
        attivita = ProcessInfo.processInfo.beginActivity(options: [.idleSystemSleepDisabled, .suddenTerminationDisabled, .automaticTerminationDisabled], reason: "Aggiornamento della tastiera")
        coda.async { // la stessa coda delle impostazioni: nessun altro parla con la tastiera
            var iniziato = false, esito: Int32 = -1, resto = ""
            do {
                try p.run()
                while case let d = err.fileHandleForReading.availableData, !d.isEmpty {
                    resto += String(decoding: d, as: UTF8.self)
                    while let a = resto.firstIndex(of: "\n") {
                        let riga = String(resto[..<a]); resto.removeSubrange(...a)
                        if riga.hasPrefix("Entering") { Task { @MainActor in self.avanza(0) } }
                        if riga.hasPrefix("["), let n = riga.dropFirst().split(separator: "]").first?.split(separator: "/").compactMap({ Double($0) }), n.count == 2, n[1] > 0 {
                            iniziato = true; Task { @MainActor in self.avanza(n[0] / n[1]) }
                        }
                    }
                }
                p.waitUntilExit(); esito = p.terminationStatus
            } catch {}
            let bene = esito == 0, scritto = iniziato
            Task { @MainActor in
                if let a = self.attivita { ProcessInfo.processInfo.endActivity(a); self.attivita = nil }; self.caricatore = nil
                if bene { self.faseFirmware = .verifica; self.aspettaVersione(f.versione, Date().addingTimeInterval(20)) }
                else if scritto { self.faseFirmware = .errore("L'aggiornamento si è interrotto. Lascia la tastiera collegata e riprova: funziona anche così.") }
                else if self.faseFirmware != nil { self.faseFirmware = self.annullato ? .scelta : .errore("Aggiornamento non partito: i tre tasti non sono stati premuti in tempo o la tastiera non è collegata. La tastiera non è cambiata.") }
                self.annullato = false; self.controlla()
            }
        }
    }
    private func avanza(_ k: Double) { if faseFirmware?.occupato == true { faseFirmware = .scrittura(k) } }
    private func aspettaVersione(_ v: String, _ fine: Date) {
        if versioneTastiera == v { faseFirmware = .fatto; return }
        guard Date() < fine else { faseFirmware = .errore("Firmware scritto, ma la tastiera non risponde ancora. Scollegala e ricollegala."); return }
        controlla()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { MainActor.assumeIsolated { self.aspettaVersione(v, fine) } }
    }
    /// Solo prima che inizi la scrittura.
    func annullaFirmware() { if faseFirmware == .attesa { annullato = true; caricatore?.terminate() } }
}

/// Impedisce di chiudere l'app mentre scrive nella tastiera.
@MainActor final class Delegato: NSObject, NSApplicationDelegate {
    static weak var modello: Modello?
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if Self.modello?.faseFirmware?.delicato == true { NSSound.beep(); return .terminateCancel }
        Self.modello?.annullaFirmware(); return .terminateNow
    }
    /// Chiusa la finestra l'app finisce: niente resta in background. Gli effetti girano nella tastiera.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { Cartella.pulisci() }
}

struct FoglioFirmware: View {
    @ObservedObject var m: Modello
    private var fase: FaseFirmware { m.faseFirmware ?? .scelta }
    private var incluso: String { FirmwareIncluso.dellApp?.versione ?? "—" }
    private var superata: Bool { m.versioneTastiera.map { $0.compare(incluso, options: .numeric) == .orderedDescending } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Firmware della SK61").font(.headline)
            contenuto.frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            HStack {
                Spacer()
                switch fase {
                case .scelta:
                    Button("Annulla", role: .cancel) { m.faseFirmware = nil }.keyboardShortcut(.cancelAction)
                    Button(m.stato == .recupero ? "Ripristina" : m.aggiornabile ? "Aggiorna" : "Reinstalla") { m.aggiornaFirmware() }
                        .keyboardShortcut(.defaultAction).disabled(superata || m.versioneTastiera == nil && m.stato != .recupero || FirmwareIncluso.dellApp == nil)
                case .attesa: Button("Annulla", role: .cancel) { m.annullaFirmware() }
                case .scrittura, .verifica: EmptyView()
                case .fatto: Button("Fine") { m.faseFirmware = nil }.keyboardShortcut(.defaultAction)
                case .errore:
                    Button("Chiudi", role: .cancel) { m.faseFirmware = nil }.keyboardShortcut(.cancelAction)
                    Button("Riprova") { m.aggiornaFirmware() }.keyboardShortcut(.defaultAction)
                }
            }.frame(minHeight: 28)
        }
        .padding(20).frame(width: 420).interactiveDismissDisabled(fase.occupato)
    }
    @ViewBuilder private var contenuto: some View {
        switch fase {
        case .scelta:
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("Nella tastiera", value: m.stato == .recupero ? "Modalità di recupero" : m.versioneTastiera ?? "Non collegata")
                LabeledContent("Incluso in Litcaps", value: incluso)
                Text(superata ? "La tastiera ha già una versione più recente." : m.aggiornabile ? "Le impostazioni restano salvate nella tastiera." : m.versioneTastiera != nil ? "La tastiera è aggiornata." : "Collega la SK61 per continuare.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        case .attesa:
            VStack(alignment: .leading, spacing: 12) {
                Text(m.stato == .recupero ? "Avvio in corso…" : "Sulla SK61 tieni premuti questi tre tasti finché le luci si spengono:")
                HStack(spacing: 8) { tasto("⇧ sinistro"); tasto("⇧ destro"); tasto("fn"); Spacer(); ProgressView().controlSize(.small) }
            }
        case .scrittura(let k):
            VStack(alignment: .leading, spacing: 10) {
                Text("Aggiornamento in corso. Lascia i tasti e non scollegare la tastiera.")
                ProgressView(value: k)
            }
        case .verifica: HStack { ProgressView().controlSize(.small); Text("Controllo della tastiera…") }
        case .fatto: Label("La SK61 ha il firmware \(m.versioneTastiera ?? incluso).", systemImage: "checkmark.circle.fill").foregroundStyle(.primary, .green)
        case .errore(let s): Label(s, systemImage: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
        }
    }
    private func tasto(_ s: String) -> some View {
        Text(s).font(.callout.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 7)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}
