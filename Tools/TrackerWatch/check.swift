// Reads candidate parameters (JSON lines from collect.py) on stdin and prints the
// ones Link Stripper's real rules don't strip, using TrackingRules.shouldStrip.
// Built together with Sources/StripperCore by find-new-trackers.sh.
import Foundation

struct Candidate: Codable {
    let name: String
    let host: String
    let source: String
    var review: String? = nil
    var knownSite: Bool? = nil
}

let rules = TrackingRules.default
let ruleDomains = Set(rules.hostNames.keys).union(rules.hostPrefixes.keys)
let decoder = JSONDecoder()
let encoder = JSONEncoder()
while let line = readLine() {
    guard let data = line.data(using: .utf8),
          let c = try? decoder.decode(Candidate.self, from: data) else { continue }
    let host = c.host.isEmpty ? "example.invalid" : c.host
    if !rules.shouldStrip(parameter: c.name, host: host) {
        var out = c
        // Sites the app already has rules for are the likeliest to need an addition.
        out.knownSite = ruleDomains.contains { TrackingRules.host(host, matches: $0) }
        print(String(data: try! encoder.encode(out), encoding: .utf8)!)
    }
}
