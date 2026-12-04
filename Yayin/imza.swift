// DoRe güncelleme imzalama aracı (release.sh kullanır).
//   imza anahtar <gizli-anahtar-dosyası>             yeni Ed25519 anahtar çifti üretir, açık anahtarı yazar
//   imza acik <gizli-anahtar-dosyası>                açık anahtarı yazar (base64)
//   imza manifest <gizli> <zip> <sürüm> <build> <zip-adresi> <notlar>   imzalı update.json'u yazar
import CryptoKit
import Foundation

func fail(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(1) }
func loadKey(_ path: String) -> Curve25519.Signing.PrivateKey {
    guard let s = try? String(contentsOfFile: path, encoding: .utf8),
          let d = Data(base64Encoded: s.trimmingCharacters(in: .whitespacesAndNewlines)),
          let k = try? Curve25519.Signing.PrivateKey(rawRepresentation: d) else { fail("gizli anahtar okunamadı: \(path)") }
    return k
}

let a = CommandLine.arguments
guard a.count >= 3 else { fail("kullanım: imza anahtar|acik|manifest …") }
switch a[1] {
case "anahtar":
    if FileManager.default.fileExists(atPath: a[2]) { fail("anahtar zaten var, üzerine yazılmadı: \(a[2])") }
    let k = Curve25519.Signing.PrivateKey()
    try! (k.rawRepresentation.base64EncodedString() + "\n").write(toFile: a[2], atomically: false, encoding: .utf8)
    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: a[2])
    print(k.publicKey.rawRepresentation.base64EncodedString())
case "acik":
    print(loadKey(a[2]).publicKey.rawRepresentation.base64EncodedString())
case "manifest":
    guard a.count == 8, let build = Int(a[5]) else { fail("kullanım: imza manifest <gizli> <zip> <sürüm> <build> <adres> <notlar>") }
    let key = loadKey(a[2])
    guard let zip = FileManager.default.contents(atPath: a[3]) else { fail("zip okunamadı: \(a[3])") }
    let sig = try! key.signature(for: zip)
    guard key.publicKey.isValidSignature(sig, for: zip) else { fail("imza doğrulanamadı") }
    let obj: [String: Any] = ["version": a[4], "build": build, "url": a[6], "notes": a[7],
                              "signature": sig.base64EncodedString(), "size": zip.count]
    let data = try! JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    print(String(data: data, encoding: .utf8)!)
default:
    fail("bilinmeyen komut: \(a[1])")
}
