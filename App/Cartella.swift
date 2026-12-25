import Foundation

/// Dove l'app tiene i suoi file. Su un disco esterno: accanto all'app, e sul Mac non resta nulla.
/// Installata sul Mac: nella cartella Libreria/Application Support, come le altre app.
enum Cartella {
    static let portatile: Bool = {
        let c = Bundle.main.bundleURL.deletingLastPathComponent()
        return c.path.hasPrefix("/Volumes/") && FileManager.default.isWritableFile(atPath: c.path)
    }()
    static let dati: URL = {
        if portatile { return Bundle.main.bundleURL.deletingLastPathComponent() }
        let c = URL.applicationSupportDirectory.appendingPathComponent("Litcaps")
        try? FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
        return c
    }()
    /// Solo dal disco esterno: toglie la posizione della finestra e la cache che macOS salva a nome dell'app.
    static func pulisci() {
        guard portatile, let id = Bundle.main.bundleIdentifier, id == "local.litcaps.mac" else { return }
        UserDefaults.standard.removePersistentDomain(forName: id)
        if let c = realpath(NSTemporaryDirectory() + "../C/" + id, nil) {
            let p = String(cString: c); free(c)
            if p.hasSuffix("/C/" + id) { try? FileManager.default.removeItem(atPath: p) }
        }
    }
}
