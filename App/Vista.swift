import SwiftUI

extension Color {
    init(_ c: RGB) { self.init(.sRGB, red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255) }
    init(_ l: Luce) { self.init(.sRGB, red: min(1, l.r), green: min(1, l.g), blue: min(1, l.b)) }
    var rgb: RGB {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .white
        func b(_ v: CGFloat) -> UInt8 { UInt8((min(1, max(0, v)) * 255).rounded()) }
        return RGB(r: b(c.redComponent), g: b(c.greenComponent), b: b(c.blueComponent))
    }
}

enum Scheda: String, CaseIterable, Identifiable {
    case temi = "Temi", luci = "Luci", scrittura = "Scrittura", avvio = "Avvio", tasti = "Tasti"
    var id: String { rawValue }
    var simbolo: String {
        switch self {
        case .temi: "paintpalette"
        case .luci: "light.max"
        case .scrittura: "character.cursor.ibeam"
        case .avvio: "power"
        case .tasti: "keyboard"
        }
    }
}

struct Finestra: View {
    @ObservedObject var m: Modello

    var body: some View {
        NavigationSplitView {
            List(Scheda.allCases, selection: $m.scheda) { s in Label(s.rawValue, systemImage: s.simbolo).tag(s) }
                .navigationSplitViewColumnWidth(180)
                .toolbar(removing: .sidebarToggle)
                .safeAreaInset(edge: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(m.stato == .recupero ? "Tastiera in recupero" : m.versioneTastiera.map { "Firmware \($0)" } ?? "Firmware").font(.caption).foregroundStyle(.secondary)
                        Button { m.faseFirmware = .scelta } label: { Text(m.stato == .recupero ? "Ripristina…" : "Aggiorna…").frame(maxWidth: .infinity) }
                            .tint(m.aggiornabile ? .accentColor : nil)
                    }.padding(12)
                }
        } detail: {
            VStack(spacing: 0) {
                VistaTastiera(m: m).padding(.top, 8).padding(.horizontal, 24)
                if m.scheda == .temi { if m.bozza == nil { Temi(m: m) } else { Form { EditorTema(m: m) }.formStyle(.grouped).scrollContentBackground(.hidden) } } else { Form { Pannello(m: m) }.formStyle(.grouped).scrollContentBackground(.hidden) }
            }
            .frame(width: 762, height: 720, alignment: .top)
            .navigationTitle((m.scheda ?? .temi).rawValue)
            .navigationSubtitle(stato)
            .toolbar {
                ToolbarItem {
                    Menu {
                        Button("Mostra animazione di avvio", systemImage: "play") { m.provaAvvio() }.disabled(m.imp.avvio == 0)
                        Divider()
                        Button("Ripristina impostazioni…", systemImage: "arrow.counterclockwise") { m.chiedi = true }
                    } label: { Label("Altro", systemImage: "ellipsis") }.menuIndicator(.hidden)
                }
            }
        }
        .sheet(isPresented: Binding(get: { m.faseFirmware != nil }, set: { if !$0, m.faseFirmware?.occupato != true { m.faseFirmware = nil } })) { FoglioFirmware(m: m) }
        .modifier(ConfermeTasti(m: m))
        .confirmationDialog("Ripristinare le impostazioni iniziali?", isPresented: $m.chiedi) {
            Button("Ripristina", role: .destructive) { m.iniziali() }
        } message: { Text("Luci, effetti e tasti personalizzati tornano come all'inizio. I tuoi temi restano.") }
        .confirmationDialog("Eliminare il tema “\(m.daEliminare?.nome ?? "")”?", isPresented: Binding(get: { m.daEliminare != nil }, set: { if !$0 { m.daEliminare = nil } }), presenting: m.daEliminare) { t in
            Button("Elimina", role: .destructive) { m.eliminaTema(t) }
        } message: { _ in Text("Non si può annullare.") }
        .alert("Tema non salvato", isPresented: Binding(get: { m.erroreTemi != nil }, set: { if !$0 { m.erroreTemi = nil } })) { Button("OK") {} } message: { Text(m.erroreTemi ?? "") }
    }
    private var stato: String {
        switch m.stato {
        case .pronta(let v): v.compare("4.6", options: .numeric) == .orderedAscending ? "SK61 collegata. È disponibile un aggiornamento del firmware" : "SK61 collegata"
        case .cerco: "Ricerca della SK61…"
        case .assente: "SK61 non collegata"
        case .recupero: "SK61 in modalità di recupero"
        case .vecchia(let v): "Firmware \(v): aggiornalo per usare l'app"
        }
    }
}

/// La tastiera in piccolo, con i colori che il tema produce davvero.
struct Miniatura: View, Equatable {
    let luci: [Luce]
    var body: some View {
        Canvas { c, s in
            let u = s.width / 15.6, b = u * 0.3
            for (t, l) in zip(tasti, luci) {
                let r = CGRect(x: b + t.x * u + u * 0.05, y: b + Double(t.riga) * u + u * 0.05, width: t.largo * u - u * 0.1, height: u * 0.9)
                c.fill(Path(roundedRect: r, cornerRadius: u * 0.18), with: .color(Color(Luce(0.16, 0.16, 0.17).verso(l, l.massimo))))
            }
        }
        .aspectRatio(15.6 / 5.6, contentMode: .fit)
        .background(Color(white: 0.07), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

struct Temi: View {
    @ObservedObject var m: Modello
    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 10) {
                ForEach(m.temiMiei) { t in
                    casella(t.nome, m.ritratti[t.id]?.luci ?? [], t.attivo(m.imp, m.colori, m.fissi), { m.applica(t) }) {
                        Button { m.modificaTema(t) } label: { Image(systemName: "pencil").frame(width: 20, height: 18).contentShape(Rectangle()) }.help("Modifica").accessibilityLabel("Modifica \(t.nome)")
                        Button { m.daEliminare = t } label: { Image(systemName: "trash").frame(width: 20, height: 18).contentShape(Rectangle()) }.help("Elimina").accessibilityLabel("Elimina \(t.nome)")
                    }.contextMenu { comandi(t) }
                }
                ForEach(Tema.tutti) { t in casella(t.nome, m.miniature[t.nome] ?? [], t.attivo(m.imp, m.colori, m.fissi), { m.applica(t) }) {
                    Button { m.personalizza(t) } label: { Image(systemName: "slider.horizontal.3").frame(width: 20, height: 18).contentShape(Rectangle()) }.help("Personalizza").accessibilityLabel("Personalizza \(t.nome)")
                }.contextMenu { Button("Personalizza…") { m.personalizza(t) } } }
                Button { m.nuovoTema() } label: {
                    VStack(spacing: 5) {
                        Color.clear.aspectRatio(15.6 / 5.6, contentMode: .fit)
                            .overlay(Image(systemName: "plus").font(.title2).foregroundStyle(.secondary))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [4])))
                            .padding(3)
                        Text("Nuovo tema").font(.callout).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Nuovo tema")
            }.padding(.horizontal, 24).padding(.vertical, 16)
        }
    }
    @ViewBuilder private func comandi(_ t: TemaPersonale) -> some View {
        Button("Modifica…") { m.modificaTema(t) }
        Button("Elimina…", role: .destructive) { m.daEliminare = t }
    }
    private func casella<A: View>(_ nome: String, _ luci: [Luce], _ attivo: Bool, _ azione: @escaping () -> Void, @ViewBuilder _ altro: () -> A) -> some View {
        VStack(spacing: 5) {
            Button(action: azione) {
                Miniatura(luci: luci).equatable().padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2.5).opacity(attivo ? 1 : 0))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(nome).accessibilityAddTraits(attivo ? .isSelected : [])
            HStack(spacing: 4) { Text(nome).font(.callout).lineLimit(1).foregroundStyle(attivo ? .primary : .secondary); altro().buttonStyle(.plain).foregroundStyle(.secondary) }
        }
    }
}

/// Colori da passare sui tasti con il mouse.
struct Pennello: View {
    @ObservedObject var m: Modello
    private let campioni: [(String, RGB)] = [("Bianco", RGB()), ("Rosso", RGB(r: 255, g: 40, b: 0)), ("Arancione", RGB(r: 255, g: 130, b: 0)), ("Giallo", RGB(r: 255, g: 220, b: 0)),
        ("Verde", RGB(r: 0, g: 255, b: 40)), ("Azzurro", RGB(r: 0, g: 220, b: 255)), ("Blu", RGB(r: 0, g: 70, b: 255)), ("Viola", RGB(r: 150, g: 0, b: 255)), ("Rosa", RGB(r: 255, g: 0, b: 130)), ("Spento", RGB(r: 0, g: 0, b: 0))]
    var body: some View {
        LabeledContent("Colore") {
            HStack(spacing: 8) {
                ForEach(campioni, id: \.0) { nome, c in
                    let scelto = m.colore.rgb == c
                    Button { m.colore = Color(c) } label: {
                        Circle().fill(Color(c)).frame(width: 20, height: 20).overlay(Circle().strokeBorder(.primary.opacity(0.2)))
                            .padding(3).overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2).opacity(scelto ? 1 : 0))
                    }.buttonStyle(.plain).accessibilityLabel(nome).accessibilityAddTraits(scelto ? .isSelected : []).help(nome)
                }
                ColorPicker("Altro colore", selection: $m.colore, supportsOpacity: false).labelsHidden()
            }
        }
        if m.azioni.count > 1 {
            Picker("Pennello", selection: Binding(get: { m.azioneVera }, set: { m.azione = $0 })) {
                if m.azioni.contains(.colora) { Text("Colora").tag(Modello.Azione.colora) }
                Text("Tieni fisso").tag(Modello.Azione.fissa); Text("Libera").tag(Modello.Azione.libera)
            }.pickerStyle(.segmented)
        }
        LabeledContent {
            if m.azioneVera == .colora { Button("Colora tutti") { m.colora(m.colore.rgb, Set(tasti.map(\.id))) } }
            else { Button("Libera tutti") { m.fissi = Modello.nessuno }.disabled(m.fissi == Modello.nessuno) }
        } label: {
            Text("Fai clic o trascina sui tasti nel disegno")
            if m.azioneVera == .fissa { Text("Questi tasti tengono il colore scelto, sopra a qualsiasi effetto.") }
            else if m.azioneVera == .libera { Text("Questi tasti tornano a seguire l'effetto.") }
            else if !m.conFissi { Text("Per tenere fissi alcuni tasti serve il firmware 4.4.") }
        }
    }
}

struct EditorTema: View {
    @ObservedObject var m: Modello
    private var nome: Binding<String> { Binding(get: { m.bozza?.nome ?? "" }, set: { m.bozza?.nome = String($0.prefix(30)) }) }
    var body: some View {
        Section { TextField("Nome", text: nome) } footer: {
            HStack {
                if let t = m.temiMiei.first(where: { $0.id == m.bozza?.id }) { Button("Elimina tema…", role: .destructive) { m.daEliminare = t } }
                Spacer()
                Button("Annulla", role: .cancel) { m.annullaTema() }.keyboardShortcut(.cancelAction)
                Button("Salva") { m.salvaTema() }.keyboardShortcut(.defaultAction).disabled(nome.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
            }.padding(.top, 8)
        }
        Pannello(m: m, tema: true)
    }
}

struct Pannello: View {
    @ObservedObject var m: Modello
    var tema = false // dentro l'editor di un tema
    var body: some View {
        switch tema ? .luci : m.scheda ?? .temi {
        case .temi: EmptyView()
        case .luci: luci
        case .scrittura: scrittura
        case .avvio: avvio
        case .tasti: tasti
        }
    }

    // MARK: Luci
    @ViewBuilder private var luci: some View {
        let modo = m.imp.modo
        if tema, !(1...2).contains(modo) { Section("Tasti a colore fisso") { Pennello(m: m) } }
        Section {
            Picker("Effetto", selection: Binding(get: { modo }, set: { n in // nell'equalizzatore la larghezza dice lo stile
                var i = m.imp; if n != modo, n == Modello.equalizzatore || modo == Modello.equalizzatore { i.larghezza = 128 }; i.modo = n; m.imp = i
            })) {
                voci(["Spento", "Colori dei tasti", "Respiro", "Ciclo di colori", "Onda", "Spirale", "Plasma", "Pioggia", "Stelle", "Fuoco", "Cometa", "Luna"] + (m.conFissi ? ["Equalizzatore", "Acquerello", "Gemme", "Vortici", "Cerchi"] : []))
            }
            if modo != 0 || m.fissi != Modello.nessuno { cursore("Luminosità", $m.imp.luminosita) }
            if modo > 1 { cursore("Velocità", $m.imp.velocita) }
            if let n = [4: "Larghezza", 5: "Larghezza", 6: "Grandezza", 7: "Scia", 8: "Quantità", 9: "Altezza", 10: "Scia", 11: "Grandezza della luna", 13: "Grandezza", 14: "Tempo su un colore", 15: "Larghezza", 16: "Spessore"][Int(modo)] { cursore(n, $m.imp.larghezza) }
            switch modo {
            case 4: Picker("Direzione", selection: $m.imp.direzione) { voci(["Destra", "Sinistra", "Basso", "Alto", "Dal centro", "Verso il centro"]) }
            case 12:
                if m.conFuochi { Picker("Stile", selection: Binding(get: { m.imp.larghezza > (m.conBarreAlte ? 6 : 5) ? UInt8(0) : m.imp.larghezza }, set: { m.imp.larghezza = $0 })) { voci(["Misto", "Lento", "Veloce", "Barre basse", "Bassi forti", "Onda"] + (m.conBarreAlte ? ["Barre alte"] : [])) } }
                Picker("Barre", selection: Binding(get: { m.imp.direzione > 2 ? UInt8(0) : m.imp.direzione }, set: { m.imp.direzione = $0 })) { voci(["Dal basso", "Dal centro", "A specchio"]) }
            case 5, 15: Picker("Direzione", selection: Binding(get: { m.imp.direzione & 1 }, set: { m.imp.direzione = $0 })) { voci(["Oraria", "Antioraria"]) }
            case 7: Picker("Direzione", selection: Binding(get: { m.imp.direzione == 3 ? UInt8(3) : 2 }, set: { m.imp.direzione = $0 })) { Text("Basso").tag(UInt8(2)); Text("Alto").tag(UInt8(3)) }
            default: EmptyView()
            }
        }
        if modo > 2 {
            Section {
                Picker("Colori", selection: $m.imp.dueColori) { Text(modo == 9 ? "Fiamma" : modo == 12 ? "Verde, giallo, rosso" : "Arcobaleno").tag(UInt8(0)); Text("Due colori").tag(UInt8(1)) }
                if m.imp.dueColori == 1 {
                    let sfondo = (7...10).contains(modo) || modo == 16
                    ColorPicker(modo == 9 || modo == 12 ? "Base" : modo == 11 ? "Luna" : sfondo ? "Effetto" : "Primo", selection: colore(\.coloreA), supportsOpacity: false)
                    ColorPicker(modo == 9 || modo == 12 ? "Punta" : modo == 11 ? "Cielo" : sfondo ? "Sfondo" : "Secondo", selection: colore(\.coloreB), supportsOpacity: false)
                }
            }
        }
        if (1...2).contains(modo) { Section { Pennello(m: m) } }
        else if m.conFissi, !tema {
            Section {
                Toggle(isOn: $m.scegliFissi) { Text("Scegli i tasti a colore fisso"); Text(m.fissi == Modello.nessuno ? "Per esempio W A S D sempre rossi, mentre il resto si muove." : "Tasti fissi: \(m.fissi.map(\.nonzeroBitCount).reduce(0, +)).") }
                if m.scegliFissi { Pennello(m: m) }
            }
        }
    }

    // MARK: Scrittura
    @ViewBuilder private var scrittura: some View {
        let e = m.imp.scrittura
        Section {
            Picker("Effetto", selection: $m.imp.scrittura) { voci(["Nessuno", "Luce", "Onda", "Macchia", "Croce", "Laser", "Mappa di calore", "Ombra"] + (m.conFuochi ? ["Fuochi d'artificio", "Cerchi nell'acqua", "Vortice", "Fulmine", "Scintille", "Prisma"] : [])) }
            if e != 0 {
                if e != 7 { cursore("Luminosità", $m.imp.luminositaEffetti) }
                if (2...5).contains(e) || e >= Modello.fuochi { cursore("Velocità", $m.imp.velocitaScrittura) }
                if (2...6).contains(e) || e >= Modello.fuochi { cursore(nomeGrandezza(e), $m.imp.grandezza) }
                cursore("Durata", $m.imp.durata)
            }
        }
        if e != 0 && e != 7 && e != 13 { // il Prisma ha già tutti i colori
            Section {
                Picker("Colore", selection: Binding(get: { e == 6 ? min(1, m.imp.tipoColore) : m.imp.tipoColore }, set: { m.imp.tipoColore = $0 })) {
                    voci(e == 6 ? ["Personalizzato", "Dal blu al rosso"] : ["Personalizzato", "Casuale", "Arcobaleno"])
                }
                if m.imp.tipoColore == 0 { ColorPicker("Tinta", selection: colore(\.coloreScrittura), supportsOpacity: false) }
            }
        }
    }

    private func nomeGrandezza(_ e: UInt8) -> String {
        switch e {
        case 2, 5, 9: "Spessore"
        case 6: "Intensità"
        case 8: "Scia"
        case 10, 12: "Grandezza"
        case 11: "Alone"
        case 13: "Larghezza"
        default: "Sfumatura"
        }
    }

    // MARK: Avvio
    @ViewBuilder private var avvio: some View {
        let a = m.imp.avvio
        Section {
            Picker("Animazione", selection: $m.imp.avvio) { voci(["Nessuna", "Dissolvenza", "Da sinistra", "Dal centro", "Arcobaleno", "Tasti sparsi", "Lama"]) }
            if a != 0 {
                cursore("Velocità", $m.imp.velocitaAvvio)
                Toggle("Anche al risveglio del Mac", isOn: Binding(get: { m.imp.avvioRisveglio == 1 }, set: { m.imp.avvioRisveglio = $0 ? 1 : 0 }))
            }
        }
        if a != 0 && a != 4 {
            Section {
                Picker("Colore", selection: $m.imp.tipoAvvio) { voci(["Del tema", "Nessuno", "Personalizzato"]) }
                if m.imp.tipoAvvio == 2 { ColorPicker("Tinta", selection: colore(\.coloreAvvio), supportsOpacity: false) }
            }
        }
        if a != 0 { Section { LabeledContent("Anteprima") { Button("Mostra", systemImage: "play.fill") { m.provaAvvio() } } } }
    }

    // MARK: Tasti
    @ViewBuilder private var tasti: some View {
        personalizzato
        SezioniConfigurazioni(m: m)
        Section {
            Toggle(isOn: Binding(get: { m.imp.frecce != 0 }, set: { m.imp.frecce = $0 ? 1 : 0 })) {
                Text("Tasti freccia")
                Text(m.imp.frecce == 0 ? "Spenti. Le frecce restano disponibili tenendo premuto fn." : "⌘ ⌥ ⌃ a destra sono ← ↓ →. Tenendo premuto fn tornano normali.")
            }
            if m.imp.frecce != 0 { Picker("Freccia su", selection: $m.imp.frecce) { Text("⇧ destro").tag(UInt8(1)); Text("Tasto -").tag(UInt8(2)) } }
        }
        Section {
            Toggle(isOn: Binding(get: { m.imp.filaInAlto != 0 }, set: { m.imp.filaInAlto = $0 ? 1 : 0 })) {
                Text("Funzioni nella fila in alto")
                Text(m.imp.filaInAlto == 0 ? "Luminosità, volume e le altre funzioni si usano con fn." : "I numeri si scrivono tenendo premuto fn.")
            }
            if m.imp.filaInAlto != 0 {
                Toggle("Numeri con ⇧ ⌃ ⌥ ⌘", isOn: Binding(get: { m.imp.filaInAlto == 1 }, set: { m.imp.filaInAlto = $0 ? 1 : 2 }))
            }
        }
        Section {
            LabeledContent("Ritardo del blocco maiuscole") {
                HStack {
                    Slider(value: Binding(get: { Double(m.imp.attesaBlocco) }, set: { m.imp.attesaBlocco = UInt8($0) }), in: 0...100).labelsHidden().frame(width: 240)
                    Text(String(format: "%.2f s", locale: Locale(identifier: "it_IT"), Double(m.imp.attesaBlocco) * 0.005 + 0.075)).monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
                }
            }
            ColorPicker("Spia del blocco maiuscole", selection: colore(\.coloreBlocco), supportsOpacity: false)
        }
    }
    @ViewBuilder private var personalizzato: some View {
        Section {
            if let id = m.daCambiare, let t = Litcaps.tasti.first(where: { $0.id == id }) {
                let nome = t.scritta.isEmpty ? "Spazio" : t.scritta
                if let a = m.attesa, a.id == id {
                    LabeledContent("Tieni premuti i due ⇧ sulla SK61") { HStack { ProgressView().controlSize(.small); Button("Annulla") { m.annullaAttesa() } } }
                } else if id == 68 {
                    Text("Il tasto fn non si può cambiare").foregroundStyle(.secondary)
                } else {
                    LabeledContent("Il tasto \(nome) scrive") {
                        HStack {
                            TextField("Carattere", text: Binding(get: { m.nuovo }, set: { m.nuovo = String($0.suffix(1)) }), prompt: Text(m.mappa[t.riga][t.colonna] == 0 ? nome : Caratteri.scritta(m.mappa[t.riga][t.colonna])))
                                .labelsHidden().textFieldStyle(.roundedBorder).multilineTextAlignment(.center).frame(width: 56).onSubmit { applica(id) }
                            Button("Applica") { applica(id) }.disabled(Caratteri.codice(m.nuovo) == nil)
                            Menu("Altro") {
                                ForEach(Caratteri.speciali, id: \.0) { s in Button(s.1) { m.assegna(s.0, id) } }
                                Divider()
                                Button("Tasto normale") { m.assegna(0, id) }.disabled(m.mappa[t.riga][t.colonna] == 0)
                            }.fixedSize()
                        }
                    }.disabled(!m.pronta || m.attesa != nil)
                }
            } else { Label("Fai clic su un tasto nel disegno, poi scegli il nuovo carattere.", systemImage: "cursorarrow.click") }
        } header: { Text("Cambia cosa scrive un tasto") } footer: {
            nota(!m.nuovo.isEmpty && Caratteri.codice(m.nuovo) == nil ? "Questo carattere non esiste nella tastiera italiana." :
                 m.daCambiare == nil || m.attesa != nil ? nil : Caratteri.codice(m.nuovo).flatMap(Caratteri.spiegazione).map { $0 + " Per conferma tieni premuti i due ⇧ sulla SK61." } ?? "Scrivi il carattere e premi Applica. Per conferma dovrai tenere premuti i due ⇧ sulla SK61.")
        }
    }
    private func applica(_ id: Int) { if let k = Caratteri.codice(m.nuovo) { m.assegna(k, id) } }

    // MARK: Pezzi comuni
    @ViewBuilder private func nota(_ s: String?) -> some View { if let s { Text(s).font(.callout).foregroundStyle(.secondary) } }
    private func voci(_ nomi: [String]) -> some View { ForEach(nomi.indices, id: \.self) { Text(nomi[$0]).tag(UInt8($0)) } }
    private func cursore(_ nome: String, _ v: Binding<UInt8>) -> some View {
        LabeledContent(nome) {
            HStack {
                Slider(value: Binding(get: { Double(v.wrappedValue) }, set: { v.wrappedValue = UInt8($0.rounded()) }), in: 0...255).labelsHidden().accessibilityLabel(nome).frame(width: 240)
                Text("\(Int((Double(v.wrappedValue) / 2.55).rounded()))%").monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
            }
        }
    }
    private func colore(_ k: WritableKeyPath<Impostazioni, RGB>) -> Binding<Color> {
        Binding(get: { Color(m.imp[keyPath: k]) }, set: { m.imp[keyPath: k] = $0.rgb })
    }
}
