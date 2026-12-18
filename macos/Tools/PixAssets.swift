import AppKit
import CoreImage

// Read the bank's BR Code without rewriting the bytes covered by its checksum.
enum PixAssets {
  private static func fields(_ value: String) -> [Int: String]? {
    var bytes = value.utf8[...]
    func number() -> Int? {
      guard bytes.count >= 2, bytes.prefix(2).allSatisfy({ (48...57).contains($0) }) else {
        return nil
      }
      defer { bytes = bytes.dropFirst(2) }
      return Int(String(decoding: bytes.prefix(2), as: UTF8.self))
    }
    var result = [Int: String]()
    while !bytes.isEmpty {
      guard let tag = number(), let length = number(), length > 0,
        bytes.count >= length, result[tag] == nil,
        let field = String(bytes: bytes.prefix(length), encoding: .utf8)
      else { return nil }
      result[tag] = field
      bytes = bytes.dropFirst(length)
    }
    return result
  }

  private static func valid(_ code: String) -> Bool {
    guard code.utf8.count <= 512, code.hasPrefix("000201"),
      code.rangeOfCharacter(from: .controlCharacters) == nil,
      let tags = fields(code), let crc = tags[63], code.hasSuffix("6304" + crc),
      tags[1] == nil || tags[1] == "11",
      (54...57).allSatisfy({ tags[$0] == nil }),
      tags[52]?.count == 4, tags[53] == "986", tags[58] == "BR",
      tags[59] != nil, tags[60] != nil,
      let extra = tags[62], let txID = fields(extra)?[5],
      txID == "***" || txID.range(of: "^[a-zA-Z0-9]{1,25}$", options: .regularExpression) != nil
    else { return false }
    let accounts = (26...51).compactMap { tags[$0] }.compactMap(fields)
      .filter { $0[0]?.lowercased() == "br.gov.bcb.pix" }
    guard accounts.count == 1, accounts[0][25] == nil, let key = accounts[0][1],
      !key.contains(where: \.isWhitespace), key.utf8.count <= 77
    else { return false }
    var checksum: UInt16 = 0xffff
    for byte in code.utf8.dropLast(4) {
      checksum ^= UInt16(byte) << 8
      for _ in 0..<8 {
        checksum = checksum & 0x8000 == 0 ? checksum << 1 : (checksum << 1) ^ 0x1021
      }
    }
    return String(format: "%04X", checksum) == crc.uppercased()
  }

  private static func qrPNG(_ code: String) -> Data? {
    guard
      let qr = CIFilter(
        name: "CIQRCodeGenerator",
        parameters: [
          "inputMessage": Data(code.utf8), "inputCorrectionLevel": "M",
        ])?.outputImage, let image = CIContext().createCGImage(qr, from: qr.extent)
    else { return nil }
    // Opaque white margin and whole modules, including in dark mode.
    let scale = 8
    let margin = 4 * scale
    let side = image.width * scale + 2 * margin
    guard
      let ctx = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue)
    else { return nil }
    ctx.setFillColor(gray: 1, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
    ctx.interpolationQuality = .none
    ctx.draw(
      image, in: CGRect(x: margin, y: margin, width: side - 2 * margin, height: side - 2 * margin))
    guard let output = ctx.makeImage() else { return nil }
    return NSBitmapImageRep(cgImage: output).representation(using: .png, properties: [:])
  }

  static func generate(_ code: String) throws -> Data {
    if code.isEmpty { return Data("null".utf8) }
    guard valid(code), let png = qrPNG(code) else {
      fputs(
        "Pix inválido. Use um Pix Copia e Cola estático, reutilizável e sem valor definido em Pix.txt.\n",
        stderr)
      exit(1)
    }
    return try JSONSerialization.data(
      withJSONObject: ["code": code, "png": png.base64EncodedString()], options: [.sortedKeys])
  }
}
let code = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
  .trimmingCharacters(in: .whitespacesAndNewlines)
try PixAssets.generate(code).write(
  to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
