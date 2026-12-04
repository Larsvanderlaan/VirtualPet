import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let arguments = CommandLine.arguments
guard arguments.count == 5 else {
    fail("Usage: swift verify-update-feed.swift APPCAST ARCHIVE EXPECTED_URL PUBLIC_KEY")
}

do {
    let feed = try Data(contentsOf: URL(fileURLWithPath: arguments[1]))
    let archive = try Data(contentsOf: URL(fileURLWithPath: arguments[2]), options: .mappedIfSafe)
    guard let publicKeyBytes = Data(base64Encoded: arguments[4]) else {
        fail("The update public key is not valid base64.")
    }
    let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: publicKeyBytes)

    // Sparkle appends the signature and byte length after the signed XML.
    let marker = Data("<!-- sparkle-signatures:\n".utf8)
    guard let trailerStart = feed.range(of: marker, options: .backwards),
          let trailer = String(data: feed[trailerStart.upperBound...], encoding: .utf8) else {
        fail("The update feed has no Sparkle signature.")
    }
    let fields = trailer.split(separator: "\n")
    let signedXML = feed[..<trailerStart.lowerBound]
    let signaturePrefix = "edSignature: "
    guard fields.count == 3, fields[0].hasPrefix(signaturePrefix),
          fields[1] == "length: \(signedXML.count)", fields[2] == "-->",
          let feedSignature = Data(base64Encoded: String(fields[0].dropFirst(signaturePrefix.count))),
          publicKey.isValidSignature(feedSignature, for: signedXML) else {
        fail("The update feed signature does not match the app's public key.")
    }

    let document = try XMLDocument(data: signedXML, options: .nodeLoadExternalEntitiesNever)
    let enclosures = try document.nodes(forXPath: "/rss/channel/item/enclosure")
    guard enclosures.count == 1, let enclosure = enclosures.first as? XMLElement,
          enclosure.attribute(forName: "url")?.stringValue == arguments[3],
          enclosure.attribute(forName: "length")?.stringValue == String(archive.count) else {
        fail("The update feed does not describe the release archive.")
    }
    let sparkleNamespace = "http://www.andymatuschak.org/xml-namespaces/sparkle"
    guard let signature = enclosure.attribute(forLocalName: "edSignature", uri: sparkleNamespace)?.stringValue,
          let archiveSignature = Data(base64Encoded: signature),
          publicKey.isValidSignature(archiveSignature, for: archive) else {
        fail("The release archive signature does not match the app's public key.")
    }
    print("Verified the update feed and archive signatures.")
} catch {
    fail("Could not verify the release update: \(error)")
}
