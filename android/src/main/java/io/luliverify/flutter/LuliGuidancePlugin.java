package io.luliverify.flutter;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.face.Face;
import com.google.mlkit.vision.face.FaceDetection;
import com.google.mlkit.vision.face.FaceDetector;
import com.google.mlkit.vision.face.FaceDetectorOptions;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.Arrays;

/** Local UI hints only. No identifiers, verification decisions or file storage. */
public final class LuliGuidancePlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private MethodChannel channel;
    private FaceDetector detector;

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        channel = new MethodChannel(binding.getBinaryMessenger(), "io.luliverify/camera_guidance");
        channel.setMethodCallHandler(this);
    }

    private void release() {
        if (detector != null) detector.close();
        detector = null;
    }

    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        release();
    }

    @Override public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        if ("close".equals(call.method)) {
            release();
            result.success(null);
            return;
        }
        if (!"observe".equals(call.method)) {
            result.notImplemented();
            return;
        }
        try {
            byte[] bytes = (byte[])call.arguments;
            Bitmap frame = BitmapFactory.decodeByteArray(bytes, 0, bytes.length);
            if (detector == null) {
                detector = FaceDetection.getClient(new FaceDetectorOptions.Builder()
                    .setClassificationMode(FaceDetectorOptions.CLASSIFICATION_MODE_ALL)
                    .setLandmarkMode(FaceDetectorOptions.LANDMARK_MODE_ALL)
                    .build());
            }
            detector.process(InputImage.fromBitmap(frame, 0)).addOnCompleteListener(task -> {
                frame.recycle();
                if (!task.isSuccessful()) {
                    result.error("unavailable", "Camera guidance unavailable", null);
                } else if (task.getResult().size() != 1) {
                    result.success(null);
                } else {
                    Face f = task.getResult().get(0);
                    result.success(Arrays.asList(f.getHeadEulerAngleY(), f.getLeftEyeOpenProbability(),
                        f.getRightEyeOpenProbability(), f.getSmilingProbability()));
                }
            });
        } catch (RuntimeException error) {
            result.error("unavailable", "Camera guidance unavailable", null);
        }
    }
}
