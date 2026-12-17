import Flutter
import CoreImage
import Vision

/// In-memory movement hints for the native prompt view.
public final class LuliGuidancePlugin: NSObject, FlutterPlugin {
    private let worker = DispatchQueue(label: "io.luliverify.guidance")
    private var expressions: CIDetector?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "io.luliverify/camera_guidance",
                                           binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(LuliGuidancePlugin(), channel: channel)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        if call.method == "close" {
            worker.async { self.expressions = nil }
            result(nil)
            return
        }
        guard call.method == "observe", let jpeg = call.arguments as? FlutterStandardTypedData else {
            result(FlutterMethodNotImplemented)
            return
        }
        worker.async {
            let hint = autoreleasepool { self.observe(jpeg.data) }
            DispatchQueue.main.async { result(hint) }
        }
    }

    private func observe(_ data: Data) -> [Double?]? {
        guard let image = CIImage(data: data) else { return nil }
        let request = VNDetectFaceRectanglesRequest()
        do {
            try VNImageRequestHandler(ciImage: image, orientation: .up).perform([request])
        } catch { return nil }
        guard let faces = request.results, faces.count == 1,
              let yaw = faces.first?.yaw?.doubleValue else { return nil }
        let degrees = yaw * 180 / Double.pi
        if abs(degrees) > 12 { return [degrees, nil, nil, nil] }
        if expressions == nil {
            expressions = CIDetector(ofType: CIDetectorTypeFace, context: nil,
                                     options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        }
        guard let features = expressions?.features(in: image, options: [
            CIDetectorEyeBlink: true, CIDetectorSmile: true
        ]), features.count == 1, let face = features.first as? CIFaceFeature,
        face.hasLeftEyePosition, face.hasRightEyePosition else { return nil }
        return [degrees, face.leftEyeClosed ? 0 : 1, face.rightEyeClosed ? 0 : 1,
                face.hasSmile ? 1 : 0]
    }
}
