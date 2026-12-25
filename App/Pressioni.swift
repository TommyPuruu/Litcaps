import AppKit

/// Tasti premuti, ricevuti da macOS SOLO mentre la finestra dell'app è in primo piano:
/// niente permesso "Monitoraggio input", niente lettura dalla tastiera, niente registrato.
@MainActor final class Ascolto {
    private weak var m: Modello?
    private var monitor: Any?

    /// Codice di macOS → (riga, colonna) sulla SK61, comprese le combinazioni con Fn.
    static let posizioni: [UInt16: (Int, Int)] = [
        53: (0, 0), 18: (0, 1), 19: (0, 2), 20: (0, 3), 21: (0, 4), 23: (0, 5), 22: (0, 6), 26: (0, 7), 28: (0, 8), 25: (0, 9), 29: (0, 10), 27: (0, 11), 24: (0, 12), 51: (0, 13),
        48: (1, 0), 12: (1, 1), 13: (1, 2), 14: (1, 3), 15: (1, 4), 17: (1, 5), 16: (1, 6), 32: (1, 7), 34: (1, 8), 31: (1, 9), 35: (1, 10), 33: (1, 11), 30: (1, 12), 42: (1, 13),
        57: (2, 0), 0: (2, 1), 1: (2, 2), 2: (2, 3), 3: (2, 4), 5: (2, 5), 4: (2, 6), 38: (2, 7), 40: (2, 8), 37: (2, 9), 41: (2, 10), 39: (2, 11), 36: (2, 12),
        56: (3, 0), 6: (3, 1), 7: (3, 2), 8: (3, 3), 9: (3, 4), 11: (3, 5), 45: (3, 6), 46: (3, 7), 43: (3, 8), 47: (3, 9), 44: (3, 10), 60: (3, 12),
        59: (4, 0), 58: (4, 1), 55: (4, 2), 49: (4, 5), 54: (4, 9), 61: (4, 10), 62: (4, 11), 63: (4, 12),
        // con Fn: frecce, Home/Fine, Pagina, cancella avanti, Invio, \ e <
        123: (4, 9), 125: (4, 10), 124: (4, 11), 126: (3, 10), 115: (2, 8), 119: (3, 8), 116: (2, 9), 121: (3, 9), 117: (0, 13), 76: (2, 12), 10: (0, 0), 50: (3, 1),
        // F1–F12
        122: (0, 1), 120: (0, 2), 99: (0, 3), 118: (0, 4), 96: (0, 5), 97: (0, 6), 98: (0, 7), 100: (0, 8), 101: (0, 9), 109: (0, 10), 103: (0, 11), 111: (0, 12)]
    /// Tasti multimediali (NX_KEYTYPE_…) → colonna della fila in alto.
    static let multimediali: [Int: Int] = [3: 1, 2: 2, 18: 7, 20: 7, 16: 8, 17: 9, 19: 9, 7: 10, 1: 11, 0: 12]
    /// Bit che distinguono destra e sinistra nei modificatori.
    private static let bit: [UInt16: UInt] = [59: 0x1, 56: 0x2, 60: 0x4, 55: 0x8, 54: 0x10, 58: 0x20, 61: 0x40, 62: 0x2000, 63: 0x800000]

    init(_ m: Modello) {
        self.m = m
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged, .systemDefined]) { [weak self] e in
            MainActor.assumeIsolated { self?.gestisci(e) ?? false } ? nil : e
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak m] _ in
            MainActor.assumeIsolated { m?.rilasciaTutto() }
        }
    }

    /// Restituisce true se l'evento va trattenuto (altrimenti la finestra farebbe "bip").
    func gestisci(_ e: NSEvent) -> Bool {
        guard let m else { return false }
        switch e.type {
        case .flagsChanged:
            m.bloccoAttivo = e.modifierFlags.contains(.capsLock)
            if e.keyCode == 57 { m.premi(57); m.rilascia(57) }
            else if let b = Self.bit[e.keyCode] { if e.modifierFlags.rawValue & b != 0 { m.premi(e.keyCode) } else { m.rilascia(e.keyCode) } }
            return false
        case .systemDefined:
            guard e.subtype.rawValue == 8, let c = Self.multimediali[(e.data1 >> 16) & 0xFFFF] else { return false }
            let codice = UInt16(1000 + c) // codice interno, fuori da quelli di macOS
            if (e.data1 >> 8) & 0xFF == 0x0A { m.premi(codice) } else { m.rilascia(codice) }
            return false
        case .keyUp:
            m.rilascia(e.keyCode); return false
        case .keyDown:
            // Non toccare ciò che si scrive altrove (pannello dei colori, finestre di conferma)
            guard !(e.window is NSPanel), !(e.window?.firstResponder is NSTextView), e.window?.attachedSheet == nil else { return false }
            if !e.isARepeat { m.premi(e.keyCode, modificatori: e.modifierFlags) }
            if e.modifierFlags.contains(.command) { return false }
            let navigazione: Set<UInt16> = [48, 49, 36, 53, 123, 124, 125, 126]
            return !(NSApplication.shared.isFullKeyboardAccessEnabled && navigazione.contains(e.keyCode))
        default: return false
        }
    }
}
