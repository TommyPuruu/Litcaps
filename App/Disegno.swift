import AppKit
import SwiftUI

/// Il disegno della tastiera. Un livello Core Animation per tasto: a ogni fotogramma cambiano solo i colori
/// diversi da prima, il resto lo compone la scheda grafica. Se non c'è nulla che si muove, o la finestra
/// non si vede, il disegno è fermo e non consuma.
struct VistaTastiera: NSViewRepresentable {
    @ObservedObject var m: Modello
    func makeNSView(context: Context) -> DisegnoTastiera { DisegnoTastiera(m) }
    func updateNSView(_ v: DisegnoTastiera, context: Context) { v.aggiorna() }
    func sizeThatFits(_ p: ProposedViewSize, nsView: DisegnoTastiera, context: Context) -> CGSize? { DisegnoTastiera.misura }
}

@MainActor final class DisegnoTastiera: NSView {
    static let u = 46.0, bordo = 12.0
    static let misura = CGSize(width: 15 * u + 2 * bordo, height: 5 * u + 2 * bordo)

    private final class Livelli {
        let fondo = CALayer(), bianca = CALayer(), nera = CALayer()
        var colore: UInt32 = .max, nero = -1.0, giu = false, scelto = false, scritta = ""
        var accesso: TastoAccessibile?
    }
    private let m: Modello
    private var livelli: [Livelli] = []
    private var orologio: CADisplayLink?
    private var osservatori: [NSObjectProtocol] = []
    private var scala = 2.0
    private var pagina: Scheda?, fuoco: DispatchWorkItem?
    private var scritte: [String: CGImage] = [:]
    private static let spazio = CGColorSpace(name: CGColorSpace.sRGB)!

    init(_ m: Modello) {
        self.m = m
        super.init(frame: CGRect(origin: .zero, size: Self.misura))
        wantsLayer = true
        layer!.backgroundColor = CGColor(gray: 0.07, alpha: 1); layer!.cornerRadius = 18; layer!.cornerCurve = .continuous
        for t in tasti {
            let l = Livelli(), r = Self.rettangolo(t)
            l.fondo.frame = r; l.fondo.cornerRadius = 8; l.fondo.cornerCurve = .continuous
            l.fondo.borderWidth = 1; l.fondo.borderColor = CGColor(gray: 1, alpha: 0.12)
            for s in [l.bianca, l.nera] { s.frame = l.fondo.bounds; s.contentsGravity = .center; l.fondo.addSublayer(s) }
            layer!.addSublayer(l.fondo); livelli.append(l)
        }
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { Self.misura }
    private static func rettangolo(_ t: Tasto) -> CGRect { CGRect(x: bordo + t.x * u + 2, y: bordo + Double(t.riga) * u + 2, width: t.largo * u - 4, height: u - 4) }

    // MARK: Quando disegnare
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        osservatori.forEach(NotificationCenter.default.removeObserver); osservatori = []
        orologio?.invalidate(); orologio = nil
        guard let window else { return }
        let o = displayLink(target: self, selector: #selector(fotogramma)); o.isPaused = true
        o.add(to: .main, forMode: .common); orologio = o
        for n in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            osservatori.append(NotificationCenter.default.addObserver(forName: n, object: window, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.ritmo() } })
        }
        osservatori.append(NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.ritmo() } })
        viewDidChangeBackingProperties(); aggiorna()
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let s = window?.backingScaleFactor ?? 2
        if s != scala { scala = s; scritte = [:]; livelli.forEach { $0.scritta = "" } }
        for l in livelli { l.bianca.contentsScale = s; l.nera.contentsScale = s }
    }
    /// 60 fotogrammi al secondo quando si scrive o si cambia qualcosa, 30 per gli effetti di fondo
    /// (e sempre in secondo piano o in Risparmio energetico), zero se è tutto fermo o la finestra non si vede.
    private func ritmo() {
        guard let o = orologio else { return }
        let f: Float = m.animando && window?.isKeyWindow == true && !ProcessInfo.processInfo.isLowPowerModeEnabled ? 60 : 30
        if o.preferredFrameRateRange.preferred != f { o.preferredFrameRateRange = CAFrameRateRange(minimum: f / 2, maximum: f, preferred: f) }
        let fermo = !(m.imp.modo > 1 || m.animando) || window?.occlusionState.contains(.visible) != true
        if o.isPaused != fermo { o.isPaused = fermo; if fermo { disegna(Date()) } }
    }
    @objc private func fotogramma() { disegna(Date()) }

    /// Qualcosa nel modello è cambiato: scritte, selezione, colori.
    func aggiorna() {
        if pagina != m.scheda || fuoco == nil, let w = window {
            pagina = m.scheda; fuoco?.cancel()
            let f = DispatchWorkItem { [weak self, weak w] in if let self, let w, w.attachedSheet == nil { w.makeFirstResponder(self) } }
            fuoco = f; DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: f)
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let blu = NSColor.controlAccentColor.cgColor
        for (t, l) in zip(tasti, livelli) {
            let (chiave, simbolo, sopra) = testo(t)
            if chiave != l.scritta {
                l.scritta = chiave
                l.bianca.contents = immagine(chiave, simbolo, sopra, .white); l.nera.contents = immagine(chiave, simbolo, sopra, .black)
                l.accesso?.setAccessibilityLabel(nome(t))
            }
            let scelto = m.scheda == .tasti && m.daCambiare == t.id
            if scelto != l.scelto { l.scelto = scelto; contorno(l, blu) }
        }
        CATransaction.commit()
        ritmo()
        if orologio?.isPaused != false { disegna(Date()) }
    }
    private func contorno(_ l: Livelli, _ blu: CGColor) {
        l.fondo.borderWidth = l.giu || l.scelto ? 3 : 1
        l.fondo.borderColor = l.giu ? .white : l.scelto ? blu : CGColor(gray: 1, alpha: 0.12)
    }
    /// Per --tempi: quanti fotogrammi si disegnano ogni secondo e quanto dura il più lento.
    private var conta = (n: 0, da: Date(), peggio: 0.0)
    private static let tempi = argomenti.contains("--tempi")
    private func disegna(_ ora: Date) {
        defer {
            if Self.tempi {
                conta.n += 1; conta.peggio = max(conta.peggio, Date().timeIntervalSince(ora))
                let s = ora.timeIntervalSince(conta.da)
                if s >= 1 { print(String(format: "%.0f fps, %.1f ms", Double(conta.n) / s, conta.peggio * 1000)); conta = (0, ora, 0) }
            }
        }
        m.anteprima.avanza(ora, m.righePremute)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (t, l) in zip(tasti, livelli) {
            let blocco = m.bloccoAttivo && t.riga == 2 && t.colonna == 0, cb = m.imp.coloreBlocco
            let luce = blocco ? Luce(Double(cb.r) / 255, Double(cb.g) / 255, Double(cb.b) / 255) : m.anteprima.luce(t)
            let v = Luce(0.16, 0.16, 0.17).verso(luce, luce.massimo)
            func b(_ x: Double) -> UInt32 { UInt32(min(255, max(0, (x * 255).rounded()))) }
            let c = b(v.r) << 16 | b(v.g) << 8 | b(v.b)
            if c != l.colore {
                l.colore = c
                l.fondo.backgroundColor = CGColor(colorSpace: Self.spazio, components: [Double(c >> 16) / 255, Double(c >> 8 & 255) / 255, Double(c & 255) / 255, 1])
            }
            let nero = (m.anteprima.nero(t.id, 0.3 * v.r + 0.59 * v.g + 0.11 * v.b, ora) * 64).rounded() / 64
            if nero != l.nero { l.nero = nero; l.nera.opacity = Float(nero); l.bianca.opacity = Float(1 - nero) }
            let giu = m.premuto(t, ora)
            if giu != l.giu {
                l.giu = giu; contorno(l, NSColor.controlAccentColor.cgColor)
                CATransaction.begin(); CATransaction.setDisableActions(false); CATransaction.setAnimationDuration(0.09)
                l.fondo.transform = giu ? CATransform3DMakeScale(0.9, 0.9, 1) : CATransform3DIdentity
                CATransaction.commit()
            }
        }
        CATransaction.commit()
    }

    // MARK: Scritte
    private static let funzioni = ["sun.min", "sun.max", "rectangle.3.group", "magnifyingglass", "mic", "moon", "backward.fill", "playpause.fill",
                                   "forward.fill", "speaker.slash.fill", "speaker.wave.1.fill", "speaker.wave.3.fill"]
    private func testo(_ t: Tasto) -> (chiave: String, simbolo: Bool, sopra: String?) {
        if !m.originali, m.imp.filaInAlto != 0, t.riga == 0, (1...12).contains(t.colonna) { return (Self.funzioni[t.colonna - 1], true, nil) }
        let s = m.scritta(t), sopra = m.sopra(t)
        return ((sopra.map { $0 + "\n" } ?? "") + (s.isEmpty ? " " : s), false, sopra)
    }
    private func immagine(_ chiave: String, _ simbolo: Bool, _ sopra: String?, _ colore: NSColor) -> CGImage? {
        let id = (colore == .white ? "b" : "n") + (simbolo ? "s" : "t") + chiave
        if let i = scritte[id] { return i }
        let misura = NSSize(width: 46, height: 40)
        guard let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(misura.width * scala), pixelsHigh: Int(misura.height * scala), bitsPerSample: 8, samplesPerPixel: 4,
                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        r.size = misura
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
        if simbolo {
            let c = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium).applying(.init(paletteColors: [colore]))
            if let i = NSImage(systemSymbolName: chiave, accessibilityDescription: nil)?.withSymbolConfiguration(c) {
                i.draw(in: NSRect(x: (misura.width - i.size.width) / 2, y: (misura.height - i.size.height) / 2, width: i.size.width, height: i.size.height))
            }
        } else {
            let p = NSMutableParagraphStyle(); p.alignment = .center
            if sopra != nil { p.maximumLineHeight = 15; p.minimumLineHeight = 15 }
            let a = NSAttributedString(string: chiave, attributes: [.font: NSFont.systemFont(ofSize: sopra != nil ? 12 : chiave.count > 1 ? 11 : 14, weight: .medium), .foregroundColor: colore, .paragraphStyle: p])
            let h = a.size().height
            a.draw(in: NSRect(x: 0, y: (misura.height - h) / 2, width: misura.width, height: h))
        }
        scritte[id] = r.cgImage
        return r.cgImage
    }

    // MARK: Mouse
    private func tasto(_ e: NSEvent) -> Tasto? {
        let p = convert(e.locationInWindow, from: nil), x = (p.x - Self.bordo) / Self.u, y = (p.y - Self.bordo) / Self.u
        return tasti.first { y >= 0 && $0.riga == Int(y) && x >= $0.x && x < $0.x + $0.largo }
    }
    /// Il cursore di testo non va da solo nei campi: chi scrive vede i tasti accendersi nel disegno.
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with e: NSEvent) { if let t = tasto(e) { tocca(t) } }
    override func mouseDragged(with e: NSEvent) { if m.pennello, let t = tasto(e) { tocca(t) } }
    fileprivate func tocca(_ t: Tasto) {
        if m.pennello { m.colora(m.colore.rgb, [t.id]) }
        else if m.scheda == .tasti { m.annullaAttesa(); m.nuovo = ""; m.daCambiare = m.daCambiare == t.id ? nil : t.id }
        else { m.premi(t) }
    }

    // MARK: VoiceOver
    private func nome(_ t: Tasto) -> String { let s = m.scritta(t); return s.isEmpty ? "Spazio" : s }
    override func accessibilityChildren() -> [Any]? {
        for (t, l) in zip(tasti, livelli) {
            let a = l.accesso ?? TastoAccessibile(self, t); l.accesso = a
            a.setAccessibilityLabel(nome(t)); a.setAccessibilitySelected(l.scelto)
            var r = Self.rettangolo(t); r.origin.y = bounds.height - r.maxY // le coordinate qui partono dal basso
            a.setAccessibilityFrameInParentSpace(r)
        }
        return livelli.compactMap(\.accesso)
    }
}

private final class TastoAccessibile: NSAccessibilityElement {
    private weak var vista: DisegnoTastiera?
    private let tasto: Tasto
    init(_ v: DisegnoTastiera, _ t: Tasto) {
        vista = v; tasto = t; super.init()
        setAccessibilityRole(.button); setAccessibilityParent(v)
    }
    override func accessibilityPerformPress() -> Bool { MainActor.assumeIsolated { vista?.tocca(tasto) }; return true }
}
