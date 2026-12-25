import Foundation
import IOKit.hid

struct RGB: Equatable { var r: UInt8 = 255, g: UInt8 = 255, b: UInt8 = 255 }

/// Stesso ordine di `settings_t` nel firmware (effects.h).
struct Impostazioni: Equatable {
    var modo: UInt8 = 1, luminosita: UInt8 = 80, velocita: UInt8 = 128
    var scrittura: UInt8 = 0, coloreScrittura = RGB(r: 0, g: 120, b: 255)
    var coloreBlocco = RGB(r: 0, g: 255, b: 0)
    var avvio: UInt8 = 0, avvioRisveglio: UInt8 = 0, filaInAlto: UInt8 = 0, attesaBlocco: UInt8 = 25
    var luminositaEffetti: UInt8 = 160, dueColori: UInt8 = 0
    var coloreA = RGB(r: 0, g: 90, b: 255), coloreB = RGB(r: 0, g: 0, b: 0)
    var direzione: UInt8 = 0, larghezza: UInt8 = 128
    var tipoColore: UInt8 = 0, velocitaScrittura: UInt8 = 128, grandezza: UInt8 = 64, durata: UInt8 = 160
    var velocitaAvvio: UInt8 = 128, tipoAvvio: UInt8 = 0, coloreAvvio = RGB(r: 130, g: 0, b: 255), frecce: UInt8 = 0

    static let formato: UInt8 = 3, lunghezza = 34
    var byte: [UInt8] {
        [modo, luminosita, velocita, scrittura, coloreScrittura.r, coloreScrittura.g, coloreScrittura.b,
         coloreBlocco.r, coloreBlocco.g, coloreBlocco.b, avvio, avvioRisveglio, filaInAlto, attesaBlocco,
         luminositaEffetti, dueColori, coloreA.r, coloreA.g, coloreA.b, coloreB.r, coloreB.g, coloreB.b,
         direzione, larghezza, tipoColore, velocitaScrittura, grandezza, durata, velocitaAvvio,
         tipoAvvio, coloreAvvio.r, coloreAvvio.g, coloreAvvio.b, frecce]
    }
    init() {}
    init(_ b: [UInt8]) {
        modo = b[0]; luminosita = b[1]; velocita = b[2]; scrittura = b[3]
        coloreScrittura = RGB(r: b[4], g: b[5], b: b[6]); coloreBlocco = RGB(r: b[7], g: b[8], b: b[9])
        avvio = b[10]; avvioRisveglio = b[11]; filaInAlto = b[12]; attesaBlocco = b[13]
        luminositaEffetti = b[14]; dueColori = b[15]; coloreA = RGB(r: b[16], g: b[17], b: b[18]); coloreB = RGB(r: b[19], g: b[20], b: b[21])
        direzione = b[22]; larghezza = b[23]; tipoColore = b[24]; velocitaScrittura = b[25]; grandezza = b[26]; durata = b[27]; velocitaAvvio = b[28]
        tipoAvvio = b[29]; coloreAvvio = RGB(r: b[30], g: b[31], b: b[32]); frecce = b[33]
    }
}

enum Errore: Error { case assente, vecchia(String), risposta }

/// Scambio di un pacchetto da 32 byte con la tastiera.
protocol Trasporto: AnyObject { func scambia(_ p: [UInt8]) throws -> [UInt8] }

/// La SK61 vera: apre solo il canale di servizio (FF60), mai quello dei tasti.
final class TastieraUSB: Trasporto {
    private let gestore: IOHIDManager, dispositivo: IOHIDDevice
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var ricevuto: [UInt8]?
    private static let modo = "sk61.lettura" as CFString

    init() throws {
        gestore = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        IOHIDManagerSetDeviceMatching(gestore, [
            kIOHIDVendorIDKey: 0x1209, kIOHIDProductIDKey: 0x6159,
            kIOHIDPrimaryUsagePageKey: 0xFF60, kIOHIDPrimaryUsageKey: 0x61] as CFDictionary)
        guard let d = (IOHIDManagerCopyDevices(gestore) as? Set<IOHIDDevice>)?.first,
              IOHIDDeviceOpen(d, 0) == kIOReturnSuccess else { buffer.deallocate(); throw Errore.assente }
        dispositivo = d
        IOHIDDeviceRegisterInputReportCallback(d, buffer, 64, { ctx, ris, _, _, _, dati, n in
            guard ris == kIOReturnSuccess, n >= 32, let ctx else { return }
            Unmanaged<TastieraUSB>.fromOpaque(ctx).takeUnretainedValue().ricevuto = Array(UnsafeBufferPointer(start: dati, count: 32))
        }, Unmanaged.passUnretained(self).toOpaque())
    }
    deinit {
        IOHIDDeviceRegisterInputReportCallback(dispositivo, buffer, 64, nil, nil)
        IOHIDDeviceClose(dispositivo, 0)
        buffer.deallocate()
    }
    func scambia(_ p: [UInt8]) throws -> [UInt8] {
        let giro = CFRunLoopGetCurrent()!
        IOHIDDeviceScheduleWithRunLoop(dispositivo, giro, Self.modo)
        defer { IOHIDDeviceUnscheduleFromRunLoop(dispositivo, giro, Self.modo) }
        ricevuto = nil
        guard IOHIDDeviceSetReport(dispositivo, kIOHIDReportTypeOutput, 0, p, p.count) == kIOReturnSuccess else { throw Errore.assente }
        let fine = Date().addingTimeInterval(1)
        while ricevuto == nil, Date() < fine { CFRunLoopRunInMode(CFRunLoopMode(Self.modo), 0.05, true) }
        guard let r = ricevuto else { throw Errore.assente }
        return r
    }
}

/// Tastiera finta per le prove: il vero codice del canale in un processo a parte.
final class TastieraFinta: Trasporto {
    private let processo = Process(), dentro = Pipe(), fuori = Pipe()
    init(_ percorso: String, shiftDopo: Int = 3) throws {
        processo.environment = ["SHIFT_DOPO": String(shiftDopo)]
        processo.executableURL = URL(fileURLWithPath: percorso)
        processo.standardInput = dentro; processo.standardOutput = fuori
        try processo.run()
    }
    deinit { processo.terminate() }
    func scambia(_ p: [UInt8]) throws -> [UInt8] {
        try dentro.fileHandleForWriting.write(contentsOf: Data(p))
        guard let d = try fuori.fileHandleForReading.read(upToCount: 32), d.count == 32 else { throw Errore.assente }
        return [UInt8](d)
    }
}

/// Comandi del firmware (vedi via.c). I tasti fissi ci sono dalla 4.4.
/// Usato solo dalla coda "sk61.canale", un pacchetto alla volta.
struct Canale: @unchecked Sendable {
    let t: Trasporto
    private func invia(_ p: [UInt8]) throws -> [UInt8] {
        let r = try t.scambia(p + Array(repeating: 0, count: 32 - p.count))
        guard r.count == 32, r[0] == p[0] else { throw Errore.risposta }
        return r
    }
    func versione() throws -> String { let r = try invia([0x02, 0x04]); return "\(r[4]).\(r[5])" }
    /// Le impostazioni viaggiano in due pacchetti: 30 byte, poi il resto.
    private func unisci(_ a: [UInt8], _ b: [UInt8]) throws -> Impostazioni {
        guard a[1] == Impostazioni.formato, b[1] == Impostazioni.formato | 0x80 else { throw Errore.risposta }
        return Impostazioni(Array(a[2..<32] + b[2..<(Impostazioni.lunghezza - 28)]))
    }
    func leggi() throws -> Impostazioni { try unisci(invia([0x20, 0]), invia([0x20, 1])) }
    @discardableResult func scrivi(_ i: Impostazioni) throws -> Impostazioni {
        let b = i.byte
        return try unisci(invia([0x21, Impostazioni.formato] + b[..<30]), invia([0x21, Impostazioni.formato | 0x80] + b[30...]))
    }
    func leggiMappa() throws -> [[UInt16]] {
        try (0..<5).map { r in
            let p = try invia([0x26, UInt8(r)])
            return (0..<14).map { UInt16(p[4 + $0 * 2]) | UInt16(p[5 + $0 * 2]) << 8 }
        }
    }
    /// false = la tastiera aspetta che si tengano premuti i due Shift.
    func scriviMappa(_ r: Int, _ m: [UInt16]) throws -> Bool {
        try invia([0x27, UInt8(r), 0, 0] + m.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] })[2] == 1
    }
    func leggiTasti() throws -> [[RGB]] {
        try (0..<5).map { r in
            var riga: [RGB] = []
            for (c, n) in [(0, 9), (9, 5)] {
                let p = try invia([0x22, UInt8(r), UInt8(c), UInt8(n)])
                for i in 0..<n { riga.append(RGB(r: p[4+i*3], g: p[5+i*3], b: p[6+i*3])) }
            }
            return riga
        }
    }
    func scriviRiga(_ r: Int, _ colori: [RGB]) throws {
        for (c, n) in [(0, 9), (9, 5)] {
            _ = try invia([0x23, UInt8(r), UInt8(c), UInt8(n)] + colori[c..<c+n].flatMap { [$0.r, $0.g, $0.b] })
        }
    }
    /// Tasti a colore fisso: per ogni riga, un bit per colonna.
    private func fissi(_ p: [UInt8]) throws -> [UInt16] { let r = try invia(p); return (0..<5).map { UInt16(r[2 + $0 * 2]) | UInt16(r[3 + $0 * 2]) << 8 } }
    func leggiFissi() throws -> [UInt16] { try fissi([0x28]) }
    @discardableResult func scriviFissi(_ f: [UInt16]) throws -> [UInt16] { try fissi([0x29, 0] + f.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }) }
    func provaAvvio() throws { _ = try invia([0x24]) }
    func iniziali() throws { _ = try invia([0x25]) }
}
