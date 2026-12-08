import CoreGraphics
import Foundation

enum PdfBatchMerger {
  static func merge(filePaths: [String], outputPath: String) throws {
    guard !filePaths.isEmpty else { throw MergeError.emptyBatch }
    let output = URL(fileURLWithPath: outputPath).standardizedFileURL.resolvingSymlinksInPath()
    let sources = filePaths.map {
      URL(fileURLWithPath: $0).standardizedFileURL.resolvingSymlinksInPath()
    }
    let files = FileManager.default
    guard !files.fileExists(atPath: output.path), !sources.contains(output) else {
      throw MergeError.invalidOutput
    }
    do {
      let pageCount = try write(sources: sources, output: output)
      guard let packet = CGPDFDocument(output as CFURL), packet.numberOfPages == pageCount else {
        throw MergeError.invalidOutput
      }
    } catch {
      if files.fileExists(atPath: output.path) { try files.removeItem(at: output) }
      throw error
    }
  }

  private static func write(sources: [URL], output: URL) throws -> Int {
    guard let context = CGContext(output as CFURL, mediaBox: nil, nil) else {
      throw MergeError.invalidOutput
    }
    defer { context.closePDF() }
    var pageCount = 0
    for source in sources {
      pageCount += try autoreleasepool {
        guard let document = CGPDFDocument(source as CFURL), !document.isEncrypted,
              document.allowsPrinting, document.numberOfPages > 0 else {
          throw MergeError.invalidSource
        }
        for index in 1...document.numberOfPages {
          guard let page = document.page(at: index) else { throw MergeError.invalidSource }
          let crop = page.getBoxRect(.cropBox).intersection(page.getBoxRect(.mediaBox))
          guard !crop.isEmpty, !crop.isInfinite else { throw MergeError.invalidSource }
          let rotated = page.rotationAngle % 180 != 0
          var bounds = CGRect(x: 0, y: 0,
                              width: rotated ? crop.height : crop.width,
                              height: rotated ? crop.width : crop.height)
          let pageInfo = [
            kCGPDFContextMediaBox as String: NSData(bytes: &bounds, length: MemoryLayout<CGRect>.size)
          ] as CFDictionary
          context.beginPDFPage(pageInfo)
          context.saveGState()
          context.concatenate(page.getDrawingTransform(.cropBox, rect: bounds, rotate: 0,
                                                        preserveAspectRatio: true))
          context.clip(to: crop)
          context.drawPDFPage(page)
          context.restoreGState()
          context.endPDFPage()
        }
        return document.numberOfPages
      }
    }
    return pageCount
  }
}

private enum MergeError: String, LocalizedError {
  case emptyBatch = "At least one PDF file is required"
  case invalidSource = "A source PDF cannot be opened or printed"
  case invalidOutput = "The PDF packet cannot be written or validated"

  var errorDescription: String? { rawValue }
}
