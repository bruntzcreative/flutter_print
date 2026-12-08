import CoreGraphics
import UIKit

final class PdfBatchPrintJob: UIPrintPageRenderer, UIPrintInteractionControllerDelegate {
  // UIKit may draw off the main thread. Closing must wait for an active draw.
  private let documentLock = NSLock()
  private var document: CGPDFDocument?
  private let pageCount: Int
  private let firstPageSize: CGSize
  private var drawError: Error?
  private var completion: ((Result<Void, Error>) -> Void)?

  init?(fileURL: URL) {
    guard let document = CGPDFDocument(fileURL as CFURL), !document.isEncrypted,
          document.allowsPrinting, document.numberOfPages > 0,
          let firstPage = document.page(at: 1) else { return nil }
    let crop = firstPage.getBoxRect(.cropBox).intersection(firstPage.getBoxRect(.mediaBox))
    guard !crop.isEmpty, !crop.isInfinite else { return nil }
    self.document = document
    pageCount = document.numberOfPages
    let rotated = firstPage.rotationAngle % 180 != 0
    firstPageSize = rotated ? CGSize(width: crop.height, height: crop.width) : crop.size
    super.init()
    headerHeight = 0
    footerHeight = 0
  }

  func present(in view: UIView, anchor: CGRect, fileName: String, options: PrintOptions?,
               completion: @escaping (Result<Void, Error>) -> Void) {
    self.completion = completion
    let printInfo = UIPrintInfo(dictionary: nil)
    printInfo.jobName = fileName
    printInfo.outputType = options?.color == false ? .grayscale : .general
    if let landscape = options?.landscape {
      printInfo.orientation = landscape ? .landscape : .portrait
    }
    if let duplex = options?.duplexMode {
      switch duplex {
      case .none:      printInfo.duplex = .none
      case .longEdge:  printInfo.duplex = .longEdge
      case .shortEdge: printInfo.duplex = .shortEdge
      }
    }

    let controller = UIPrintInteractionController.shared
    controller.printInfo = printInfo
    controller.printPageRenderer = self
    controller.delegate = self
    let handler: UIPrintInteractionController.CompletionHandler = { [self] _, _, error in
      finish(error: error)
    }
    let presented = UIDevice.current.userInterfaceIdiom == .pad
      ? controller.present(from: anchor, in: view, animated: true, completionHandler: handler)
      : controller.present(animated: true, completionHandler: handler)
    if !presented { finish(error: PrintError.notPresented) }
  }

  override var numberOfPages: Int { pageCount }

  override func drawPage(at pageIndex: Int, in printableRect: CGRect) {
    documentLock.lock()
    defer { documentLock.unlock() }
    guard pageIndex >= 0, pageIndex < pageCount, let document,
          let page = document.page(at: pageIndex + 1),
          let context = UIGraphicsGetCurrentContext() else {
      drawError = PrintError.invalidPage
      return
    }
    let crop = page.getBoxRect(.cropBox).intersection(page.getBoxRect(.mediaBox))
    let paper = paperRect
    guard !crop.isEmpty, !crop.isInfinite,
          !printableRect.isEmpty, !printableRect.isInfinite,
          paper.height.isFinite, paper.height > 0 else {
      drawError = PrintError.invalidPage
      return
    }
    // Convert UIKit's imageable area to Quartz coordinates before fitting the PDF.
    let target = CGRect(x: printableRect.minX, y: paper.height - printableRect.maxY,
                        width: printableRect.width, height: printableRect.height)
    let transform = page.getDrawingTransform(.cropBox, rect: target, rotate: 0,
                                             preserveAspectRatio: true)
    context.saveGState()
    context.translateBy(x: 0, y: paper.height)
    context.scaleBy(x: 1, y: -1)
    context.concatenate(transform)
    context.clip(to: crop)
    context.drawPDFPage(page)
    context.restoreGState()
  }

  func printInteractionController(_ controller: UIPrintInteractionController,
                                  choosePaper paperList: [UIPrintPaper]) -> UIPrintPaper {
    UIPrintPaper.bestPaper(forPageSize: firstPageSize, withPapersFrom: paperList)
  }

  private func finish(error: Error?) {
    documentLock.lock()
    guard let completion else {
      documentLock.unlock()
      return
    }
    // UIKit can retain its last renderer; release the caller and file at completion.
    self.completion = nil
    document = nil
    let failure = error ?? drawError
    documentLock.unlock()
    if let failure {
      completion(.failure(failure))
    } else {
      completion(.success(()))
    }
  }
}

private enum PrintError: String, LocalizedError {
  case invalidPage = "A PDF page could not be rendered"
  case notPresented = "Failed to present the print dialog"

  var errorDescription: String? { rawValue }
}
