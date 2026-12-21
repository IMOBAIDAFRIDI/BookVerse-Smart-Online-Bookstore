package com.bookverse.bookverse

import android.Manifest
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Camera mood for the reader: CameraX frames -> MediaPipe Face Landmarker (on the phone) ->
 * 52 blendshape scores sent to Dart. Frames and scores are never saved or uploaded.
 */
class MainActivity : FlutterFragmentActivity() {
    private var sink: EventChannel.EventSink? = null
    private var landmarker: FaceLandmarker? = null
    private var provider: ProcessCameraProvider? = null
    private var executor: ExecutorService? = null
    private var pendingStart: MethodChannel.Result? = null
    private var lastFrame = 0L
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(messenger, "bookverse/face_mood/scores").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, events: EventChannel.EventSink?) { sink = events }
            override fun onCancel(args: Any?) { sink = null }
        })
        MethodChannel(messenger, "bookverse/face_mood").setMethodCallHandler { call, result ->
            when (call.method) {
                "supported" -> result.success(true)
                "start" -> if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
                    startCamera(result)
                } else {
                    pendingStart = result
                    ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.CAMERA), 7301)
                }
                "stop" -> { stopCamera(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 7301) return
        val r = pendingStart ?: return
        pendingStart = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) startCamera(r) else r.error("NotAllowedError", "Camera permission was not given", null)
    }

    private fun startCamera(result: MethodChannel.Result) {
        try {
            stopCamera()
            landmarker = FaceLandmarker.createFromOptions(this, FaceLandmarker.FaceLandmarkerOptions.builder()
                .setBaseOptions(BaseOptions.builder().setModelAssetPath("face_landmarker.task").build())
                .setRunningMode(RunningMode.VIDEO).setNumFaces(1).setOutputFaceBlendshapes(true).build())
            val ex = Executors.newSingleThreadExecutor().also { executor = it }
            val future = ProcessCameraProvider.getInstance(this)
            future.addListener({
                try {
                    val p = future.get().also { provider = it }
                    val analysis = ImageAnalysis.Builder()
                        .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                        .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888).build()
                    analysis.setAnalyzer(ex) { proxy ->
                        val now = SystemClock.uptimeMillis()
                        if (now - lastFrame < 700) { proxy.close(); return@setAnalyzer }
                        lastFrame = now
                        val bmp = proxy.toBitmap()
                        proxy.close()
                        val res = landmarker?.detectForVideo(BitmapImageBuilder(bmp).build(), now)
                        bmp.recycle()
                        val shapes = res?.faceBlendshapes()?.orElse(null)?.firstOrNull()
                        val out: Map<String, Double>? = shapes?.associate { it.categoryName() to it.score().toDouble() }
                        main.post { sink?.success(out) }
                    }
                    p.unbindAll()
                    p.bindToLifecycle(this, CameraSelector.DEFAULT_FRONT_CAMERA, analysis)
                    result.success(true)
                } catch (e: Exception) {
                    stopCamera(); result.error("CameraError", e.message, null)
                }
            }, ContextCompat.getMainExecutor(this))
        } catch (e: Exception) {
            stopCamera(); result.error("CameraError", e.message, null)
        }
    }

    private fun stopCamera() {
        provider?.unbindAll(); provider = null
        executor?.shutdown(); executor = null
        landmarker?.close(); landmarker = null
    }

    override fun onDestroy() { stopCamera(); super.onDestroy() }
}
