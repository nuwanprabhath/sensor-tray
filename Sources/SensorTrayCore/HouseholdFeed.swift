import CryptoKit
import Foundation

/// The away-from-home widget feed: what the widgets show, compressed,
/// encrypted and relayed through ntfy.sh, and unlocked by a public web page
/// (`site/widget`) with the secret in its share link.
///
/// The secret is the only thing that matters: it gives both the name of the
/// ntfy topic and the AES-256-GCM key, so neither the relay nor anyone
/// reading this code can read or forge readings. It follows `#` in the link,
/// which a browser never sends to a server.
///
/// A message is `base64(nonce ‖ ciphertext ‖ tag)` of raw-deflated JSON:
///
///     {"v":1,"at":<unix minutes>,"every":<minutes>,"s":[sensor, …]}
///
/// The page derives the same values, so change the format only with it.
public enum HouseholdFeed {
    public static let pageURL = "https://nuwanprabhath.github.io/sensor-tray/widget/"
    /// ntfy turns longer messages into file attachments.
    public static let maxBytes = 4000

    public static func randomSecret() -> String {
        var generator = SystemRandomNumberGenerator()
        return base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
    }

    public static func isValidSecret(_ secret: String) -> Bool {
        secret.count >= 32 && secret.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }

    public static func topic(for secret: String) -> String {
        "tray-s-" + digest("topic:" + secret).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    public static func link(secret: String) -> String { pageURL + "#" + secret }

    /// nil without sensors or a proper secret. Trend lines get coarser until
    /// the message fits.
    public static func message(cards: [WebCard], at: Int, every: Int, secret: String) -> String? {
        guard !cards.isEmpty, isValidSecret(secret) else { return nil }
        for slots in [96, 48, 24, 0] {
            let body: [String: Any] = ["v": 1, "at": at, "every": every,
                                       "s": cards.map { sensor($0, at: at, slots: slots) }]
            guard let json = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]),
                  let packed = try? (json as NSData).compressed(using: .zlib) as Data,   // raw deflate
                  let sealed = try? AES.GCM.seal(packed, using: key(for: secret)).combined else { return nil }
            let message = sealed.base64EncodedString()
            if message.utf8.count <= maxBytes { return message }
        }
        return nil
    }

    /// The JSON inside a message, or nil if this secret didn't seal it.
    public static func open(_ message: String, secret: String) -> Data? {
        guard let sealed = Data(base64Encoded: message),
              let box = try? AES.GCM.SealedBox(combined: sealed),
              let packed = try? AES.GCM.open(box, using: key(for: secret)) else { return nil }
        return try? (packed as NSData).decompressed(using: .zlib) as Data
    }

    /// Short keys; temperatures are tenths of a degree, humidity whole percent.
    private static func sensor(_ card: WebCard, at: Int, slots: Int) -> [String: Any] {
        func tenths(_ value: Double) -> Int { Int((value * 10).rounded()) }
        var out: [String: Any] = ["n": String(card.name.prefix(40)), "c": card.color, "k": card.kind]
        if card.outdoor { out["o"] = 1 }
        if card.stale { out["x"] = 1 }
        if let v = card.temp { out["t"] = tenths(v) }
        if let v = card.humidity { out["h"] = Int(v.rounded()) }
        if let v = card.at { out["m"] = v / 60 }
        if let v = card.battery { out["b"] = v }
        if let v = card.pm25 { out["p"] = v }
        if let v = card.allergen { out["al"] = v }
        if let v = card.level { out["lv"] = v }
        if let v = card.state { out["st"] = v }
        if let v = card.filterPercent { out["fp"] = v }
        if let v = card.warning { out["w"] = v }
        if let v = card.low { out["lo"] = tenths(v) }
        if let v = card.high { out["hi"] = tenths(v) }
        if slots > 0 {
            // The last 24 hours, oldest slot first; gaps stay null.
            var sums = [Double](repeating: 0, count: slots), counts = [Int](repeating: 0, count: slots)
            for point in card.spark {
                let slot = (Int(point[0]) - (at - 1440)) * slots / 1440
                guard slot >= 0 && slot <= slots else { continue }
                sums[min(slot, slots - 1)] += point[1]
                counts[min(slot, slots - 1)] += 1
            }
            out["sp"] = (0..<slots).map { counts[$0] > 0 ? tenths(sums[$0] / Double(counts[$0])) : NSNull() as Any }
        }
        return out
    }

    private static func digest(_ text: String) -> Data { Data(SHA256.hash(data: Data(text.utf8))) }

    private static func key(for secret: String) -> SymmetricKey { SymmetricKey(data: digest("key:" + secret)) }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
