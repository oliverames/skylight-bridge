import CryptoKit
import Foundation

enum PhotoDeduplication {
    static let tagPrefix = "[sb:"
    static let hashLength = 12

    static func tag(forRenderedHash hash: String) -> String {
        let shortened = String(hash.prefix(hashLength))
        return "\(tagPrefix)\(shortened)]"
    }

    static func hash(fromCaption caption: String?) -> String? {
        guard let caption else { return nil }
        var extractedHash: String?
        var searchStart = caption.startIndex
        while let range = caption.range(of: tagPrefix, range: searchStart..<caption.endIndex) {
            defer { searchStart = range.upperBound }
            let afterPrefix = caption[range.upperBound...]
            guard let closeBracket = afterPrefix.firstIndex(of: "]") else { continue }
            let candidate = String(afterPrefix[..<closeBracket])
            guard candidate.count == hashLength, candidate.allSatisfy(\.isHexDigit) else {
                continue
            }
            extractedHash = candidate
        }
        return extractedHash
    }

    static func caption(withUserCaption userCaption: String?, renderedHash: String) -> String? {
        let tag = tag(forRenderedHash: renderedHash)
        guard let userCaption, !userCaption.isEmpty else {
            return tag
        }
        return "\(userCaption) \(tag)"
    }

    static func sourceFingerprint(
        for asset: ApplePhotoAssetSnapshot,
        maximumLongEdge: Int,
        jpegQuality: Double,
        backgroundColor: AppleRGBColor? = nil
    ) -> String {
        var fields: [String] = [
            asset.id,
            asset.modificationDate.map { String($0.timeIntervalSinceReferenceDate) } ?? "-",
            asset.adjustmentDate.map { String($0.timeIntervalSinceReferenceDate) } ?? "-",
            String(asset.pixelWidth),
            String(asset.pixelHeight),
            asset.hasAdjustments ? "adjusted" : "original",
            String(maximumLongEdge),
            String(format: "%.4f", jpegQuality)
        ]
        if let backgroundColor {
            fields.append(contentsOf: [
                String(backgroundColor.red),
                String(backgroundColor.green),
                String(backgroundColor.blue)
            ])
        }
        return fields.joined(separator: "|")
    }

    static func findDuplicate(
        renderedHash: String,
        in messages: [SkylightResource<SkylightPhotoMessageAttributes>]
    ) -> String? {
        let shortHash = String(renderedHash.prefix(hashLength))
        for message in messages {
            if let hash = hash(fromCaption: message.attributes.caption), hash == shortHash {
                return message.id
            }
        }
        return nil
    }
}
