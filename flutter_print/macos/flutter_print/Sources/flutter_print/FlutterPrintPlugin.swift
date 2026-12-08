import Cocoa
import FlutterMacOS

public class FlutterPrintPlugin: NSObject, FlutterPlugin, FlutterPrintApi {
  func prepareBatch(filePaths: [String], outputPath: String,
                    completion: @escaping (Result<Void, Error>) -> Void) {
    completion(.failure(PigeonError(code: "UNSUPPORTED_PLATFORM",
                                    message: "Batch preparation is only supported on Android and iOS",
                                    details: nil)))
  }

  func printBatch(filePaths: [String], options: PrintOptions?,
                  completion: @escaping (Result<Void, Error>) -> Void) {
    completion(.failure(PigeonError(code: "UNSUPPORTED_PLATFORM",
                                    message: "Batch printing is only supported on Android and iOS",
                                    details: nil)))
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = FlutterPrintPlugin()
    FlutterPrintApiSetup.setUp(binaryMessenger: registrar.messenger, api: instance)
  }
}
