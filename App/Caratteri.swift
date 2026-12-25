import AppKit
import Carbon.HIToolbox

/// Da codice USB del tasto a carattere scritto, secondo la disposizione attiva in macOS, e viceversa.
/// Il codice è lo stesso di remap.c: tasto + 0x200 (Shift) + 0x400 (option).
enum Caratteri {
    /// Codice USB → codice di macOS.
    static let mac: [UInt8: UInt16] = [
        0x04: 0, 0x05: 11, 0x06: 8, 0x07: 2, 0x08: 14, 0x09: 3, 0x0A: 5, 0x0B: 4, 0x0C: 34, 0x0D: 38, 0x0E: 40, 0x0F: 37, 0x10: 46,
        0x11: 45, 0x12: 31, 0x13: 35, 0x14: 12, 0x15: 15, 0x16: 1, 0x17: 17, 0x18: 32, 0x19: 9, 0x1A: 13, 0x1B: 7, 0x1C: 16, 0x1D: 6,
        0x1E: 18, 0x1F: 19, 0x20: 20, 0x21: 21, 0x22: 23, 0x23: 22, 0x24: 26, 0x25: 28, 0x26: 25, 0x27: 29,
        0x28: 36, 0x29: 53, 0x2A: 51, 0x2B: 48, 0x2C: 49, 0x2D: 27, 0x2E: 24, 0x2F: 33, 0x30: 30, 0x31: 42, 0x33: 41, 0x34: 39, 0x35: 50,
        0x36: 43, 0x37: 47, 0x38: 44, 0x64: 10, 0x4A: 115, 0x4B: 116, 0x4C: 117, 0x4D: 119, 0x4E: 121, 0x4F: 124, 0x50: 123, 0x51: 125, 0x52: 126]
    /// Tasti senza carattere: (codice, nome, simbolo sul tasto).
    static let speciali: [(UInt16, String, String)] = [
        (0x29, "Esc", "esc"), (0x2B, "Tab", "⇥"), (0x28, "Invio", "↩"), (0x2A, "Cancella", "⌫"), (0x4C, "Cancella avanti", "⌦"), (0x2C, "Spazio", "␣"),
        (0x50, "Freccia sinistra", "←"), (0x4F, "Freccia destra", "→"), (0x52, "Freccia su", "↑"), (0x51, "Freccia giù", "↓"),
        (0x4A, "Inizio", "↖"), (0x4D, "Fine", "↘"), (0x4B, "Pagina su", "⇞"), (0x4E, "Pagina giù", "⇟")]

    private static let tavola: [UInt16: String] = {
        var t: [UInt16: String] = [:]
        guard let f = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let p = TISGetInputSourceProperty(f, kTISPropertyUnicodeKeyLayoutData) else { return t }
        let dati = Unmanaged<CFData>.fromOpaque(p).takeUnretainedValue() as Data
        dati.withUnsafeBytes { b in
            let l = b.bindMemory(to: UCKeyboardLayout.self).baseAddress!
            for (hid, codice) in mac where hid <= 0x38 || hid == 0x64 {
                if speciali.contains(where: { $0.0 == UInt16(hid) }) { continue }
                for (m, stato) in [(UInt16(0), UInt32(0)), (0x200, 2), (0x400, 8), (0x600, 10)] {
                    var morto: UInt32 = 0, n = 0, c = [UniChar](repeating: 0, count: 4)
                    // 205 = tastiera europea (ISO), come si presenta la SK61
                    guard UCKeyTranslate(l, codice, UInt16(kUCKeyActionDisplay), stato, 205, OptionBits(kUCKeyTranslateNoDeadKeysMask), &morto, 4, &n, &c) == noErr, n > 0 else { continue }
                    let s = String(utf16CodeUnits: c, count: n)
                    if s.unicodeScalars.allSatisfy({ $0.value > 32 && $0.value != 127 && !(0xE000...0xF8FE).contains($0.value) }) { t[m | UInt16(hid)] = s }
                }
            }
        }
        return t
    }()
    private static let inverso: [String: UInt16] = {
        var r: [String: UInt16] = [:]
        for (k, s) in tavola.sorted(by: { ($0.key >> 8, $0.key) < ($1.key >> 8, $1.key) }) where r[s] == nil { r[s] = k }
        return r
    }()
    /// Il carattere con Shift, se il codice è un tasto intero (senza Shift/option incorporati) e cambia davvero.
    static func conShift(_ k: UInt16) -> String? {
        guard k < 0x100, let s = tavola[k], let g = tavola[0x200 | k], g != s, g != s.uppercased() else { return nil }
        return g
    }
    /// Spiega cosa farà il tasto a cui si assegna questo codice.
    static func spiegazione(_ k: UInt16) -> String? {
        guard let s = tavola[k] else { return nil }
        if k >= 0x100 {
            let base = tavola[k & 0xFF] ?? ""
            return "Scriverà \(s) da solo." + (k >> 8 == 2 && !base.isEmpty ? " Per avere \(base) da solo e \(s) con ⇧, scrivi \(base)." : "")
        }
        var p = ["\(s) da solo"]
        if let g = tavola[0x200 | k], g != s { p.append("\(g) con ⇧") }
        if let o = tavola[0x400 | k], o != s { p.append("\(o) con ⌥") }
        return "Funzionerà come il tasto originale: " + p.joined(separator: ", ") + "."
    }
    static func codice(_ s: String) -> UInt16? { inverso[s] }
    /// Cosa mostrare sul tasto: le lettere maiuscole, come sulla tastiera vera.
    static func scritta(_ k: UInt16) -> String {
        if let s = speciali.first(where: { $0.0 == k }) { return s.2 }
        guard let s = tavola[k] else { return "?" }
        return k < 0x100 && k <= 0x1D ? s.uppercased() : k >= 0x200 && k & 0xFF <= 0x1D && k >> 8 == 2 ? s : s
    }
}
