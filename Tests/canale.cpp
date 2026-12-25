// Prova sulla tastiera vera: il canale di servizio deve rifiutare tutto tranne versione e tempo.
#include "../Caricatore/via.hpp"
#include <cstdio>
int main() {
    auto dev = sk61::open_hid_rw(sk61::find_via_path());
    struct { const char* n; std::vector<std::uint8_t> p; bool refused; } t[] = {
        {"leggere i tasti premuti", {0x02, 0x03}, true}, {"leggere la mappa", {0x04, 0, 1, 1}, true},
        {"leggere la mappa a blocchi", {0x12, 0, 0, 28}, true}, {"leggere le macro", {0x0E, 0, 0, 28}, true},
        {"leggere le luci", {0x08, 3, 1}, true}, {"aggiornare senza tasti", {0x0B}, false}, {"versione", {0x02, 0x04}, false}};
    int bad = 0;
    for (auto& x : t) {
        auto r = sk61::via_exchange(*dev, x.p, 1500);
        bool ok = x.refused ? r[0] == 0xFF : r[0] == x.p[0];
        for (int i = x.refused ? 1 : 6; i < 32; i++) ok = ok && r[i] == 0;
        std::printf("%s %-28s risposta %02x %02x %02x %02x %02x %02x\n", ok ? "ok    " : "ERRORE", x.n, r[0], r[1], r[2], r[3], r[4], r[5]);
        bad += !ok;
    }
    return bad;
}
