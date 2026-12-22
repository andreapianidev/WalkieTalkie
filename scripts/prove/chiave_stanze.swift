//creato da Andrea Piani - 22/12/26 - https://www.andreapiani.com - chiave_stanze.swift
//  Il collegamento alle stanze accetta il server vero e rifiuta chi ha un'altra
//  chiave. La si lancia con prova_chiave_stanze.sh, che mette un finto server in locale.

import Foundation

@main
struct Prova {
    static func apre(_ host: String, _ port: UInt16, _ keys: Set<String>) async -> Bool {
        let link = StreamLink(host: host, port: port, keys: keys)
        defer { link.close() }
        do { try await link.open(timeout: .seconds(8)); return true } catch { return false }
    }

    static func main() async {
        let finto = UInt16(CommandLine.arguments[1])!, riserva = UInt16(CommandLine.arguments[2])!
        let server = TalkyRoom.server, keys = TalkyRoom.serverKeys
        let conRiserva = riserva == 0 ? true : await apre("127.0.0.1", riserva, keys)
        let prove: [(String, Bool, Bool)] = [
            ("server vero", await apre(server.host, server.port, keys), true),
            ("server vero, chiave diversa attesa", await apre(server.host, server.port, ["x"]), false),
            ("impostore", await apre("127.0.0.1", finto, keys), false),
            ("impostore come server pubblico", await apre("127.0.0.1", finto, []), true),
            ("chiave di riserva", conRiserva, true),
        ]
        for (nome, esito, atteso) in prove { print(esito == atteso ? "OK  " : "NO  ", nome) }
        exit(prove.allSatisfy { $0.1 == $0.2 } ? 0 : 1)
    }
}
