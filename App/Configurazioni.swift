import SwiftUI

/// Una disposizione dei tasti salvata: caratteri personalizzati, frecce e fila in alto.
struct TastiSalvati: Codable, Identifiable, Equatable, Conservabile {
    var id = UUID(), nome: String, mappa: [[UInt16]], frecce: UInt8, filaInAlto: UInt8
    /// Solo ciò che la tastiera accetterebbe (remap.c).
    var valido: Bool {
        mappa.count == 5 && mappa.allSatisfy { $0.count == 14 } && mappa[4][12] == 0 && frecce <= 2 && filaInAlto <= 2 &&
            mappa.joined().allSatisfy { $0 == 0 || $0 & ~0x6FF == 0 && Caratteri.mac[UInt8($0 & 0xFF)] != nil }
    }
}

extension Modello {
    static let vuota = Array(repeating: Array(repeating: UInt16(0), count: 14), count: 5)
    /// Il disegno mostra i tasti di partenza, senza cambiare nulla nella tastiera.
    var originali: Bool { mostraOriginali && scheda == .tasti }
    var tuttiOriginali: Bool { mappa == Self.vuota && imp.frecce == 0 && imp.filaInAlto == 0 }

    /// Togliere le personalizzazioni non richiede gli Shift.
    func tastiOriginali() { mostraOriginali = false; daCambiare = nil; applica(mappa: Self.vuota, frecce: 0, filaInAlto: 0) }

    func inUso(_ t: TastiSalvati) -> Bool { t.mappa == mappa && t.frecce == imp.frecce && t.filaInAlto == imp.filaInAlto }
    func usa(_ t: TastiSalvati) { mostraOriginali = false; daCambiare = nil; applica(mappa: t.mappa, frecce: t.frecce, filaInAlto: t.filaInAlto, da: t.id) }
    /// Stesso nome = sostituisce quella esistente (il pulsante lo dice).
    func salvaTasti(_ nome: String) -> Bool {
        let n = nome.trimmingCharacters(in: .whitespaces); guard !n.isEmpty, pronta else { return false }
        var tutti = tastiSalvati; let i = omonima(n)
        let t = TastiSalvati(id: i.map { tutti[$0].id } ?? UUID(), nome: n, mappa: mappa, frecce: imp.frecce, filaInAlto: imp.filaInAlto)
        if let i { tutti[i] = t } else { tutti.append(t) }
        return conservaTasti(tutti)
    }
    func omonima(_ nome: String) -> Int? {
        let n = nome.trimmingCharacters(in: .whitespaces)
        return tastiSalvati.firstIndex { $0.nome.caseInsensitiveCompare(n) == .orderedSame }
    }
    func eliminaTasti(_ t: TastiSalvati) { _ = conservaTasti(tastiSalvati.filter { $0.id != t.id }) }
    private func conservaTasti(_ t: [TastiSalvati]) -> Bool {
        do { try archivioTasti.scrivi(t); tastiSalvati = t; return true } catch { erroreTemi = error.localizedDescription; return false }
    }
}

/// Le due sezioni nella pagina Tasti.
struct SezioniConfigurazioni: View {
    @ObservedObject var m: Modello
    @State private var nome = ""

    var body: some View {
        Section {
            Toggle("Mostra i tasti originali nel disegno", isOn: $m.mostraOriginali)
            LabeledContent {
                Button("Ripristina…") { m.chiediOriginali = true }.disabled(!m.pronta || m.attesa != nil || m.tuttiOriginali)
            } label: { Text("Torna ai tasti originali") }
        }
        Section {
            ForEach(m.tastiSalvati) { t in riga(t) }
            LabeledContent {
                HStack {
                    TextField("Nome", text: $nome, prompt: Text("Nome")).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 180).onSubmit(salva)
                    Button(m.omonima(nome) == nil ? "Salva" : "Sostituisci", action: salva)
                        .disabled(!m.pronta || m.attesa != nil || nome.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } label: { Text("Salva i tasti attuali") }
        } header: { Text("Configurazioni dei tasti") } footer: {
            Text("Salvano i caratteri personalizzati, le frecce e la fila in alto.").font(.callout).foregroundStyle(.secondary)
        }
    }
    private func salva() { if m.salvaTasti(nome) { nome = "" } }

    private func riga(_ t: TastiSalvati) -> some View {
        LabeledContent {
            HStack {
                if let a = m.attesa, a.da == t.id {
                    Text("Tieni premuti i due ⇧ sulla SK61"); ProgressView().controlSize(.small)
                    Button("Annulla") { m.annullaAttesa() }
                } else {
                    if m.inUso(t) { Label("In uso", systemImage: "checkmark").foregroundStyle(.secondary) }
                    else { Button("Usa") { m.usa(t) }.disabled(!m.pronta || m.attesa != nil) }
                    Button("Elimina", systemImage: "trash") { m.tastiDaEliminare = t }.labelStyle(.iconOnly).buttonStyle(.borderless).help("Elimina")
                }
            }
        } label: { Text(t.nome) }
    }
}

/// Le conferme, attaccate alla finestra.
struct ConfermeTasti: ViewModifier {
    @ObservedObject var m: Modello
    func body(content: Content) -> some View {
        content
            .confirmationDialog("Tornare ai tasti originali?", isPresented: $m.chiediOriginali) {
                Button("Ripristina", role: .destructive) { m.tastiOriginali() }
            } message: { Text("Toglie i caratteri personalizzati e spegne le frecce e le funzioni nella fila in alto. Luci e configurazioni salvate restano.") }
            .confirmationDialog("Eliminare la configurazione “\(m.tastiDaEliminare?.nome ?? "")”?", isPresented: Binding(get: { m.tastiDaEliminare != nil }, set: { if !$0 { m.tastiDaEliminare = nil } }), presenting: m.tastiDaEliminare) { t in
                Button("Elimina", role: .destructive) { m.eliminaTasti(t) }
            } message: { _ in Text("I tasti della tastiera non cambiano. Non si può annullare.") }
    }
}
