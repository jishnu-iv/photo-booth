package com.example.merge_ai

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.YuvImage
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.gesturerecognizer.GestureRecognizer
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * MediaPipe hand-gesture recognition (thumbs up, open palm, ...) on a crop of
 * a camera frame around the visitor's hand.
 *
 * Visitors stand 1-2 m away, so a hand is tiny in the full frame. Dart finds
 * the wrist with ML Kit pose detection and sends a square crop region around
 * it (in upright image coordinates); the crop is scaled up before
 * recognition, which makes the palm detector work at that distance.
 */
class HandGestureRecognizer(private val context: Context) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var recognizer: GestureRecognizer? = null
    private var initError: String? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "recognize" -> worker.execute {
                val reply = try {
                    recognize(call)
                } catch (e: Throwable) {
                    Log.w(TAG, "recognize failed", e)
                    mapOf("error" to e.toString())
                }
                main.post { result.success(reply) }
            }
            "warmUp" -> worker.execute {
                val reply = warmUp()
                main.post { result.success(reply) }
            }
            else -> result.notImplemented()
        }
    }

    private fun ensureRecognizer(): GestureRecognizer? {
        recognizer?.let { return it }
        if (initError != null) return null
        return try {
            val base = BaseOptions.builder()
                .setModelAssetPath("gesture_recognizer.task")
                .setDelegate(Delegate.CPU)
                .build()
            val options = GestureRecognizer.GestureRecognizerOptions.builder()
                .setBaseOptions(base)
                .setRunningMode(RunningMode.IMAGE)
                .setNumHands(1)
                .setMinHandDetectionConfidence(0.35f)
                .setMinHandPresenceConfidence(0.35f)
                .setMinTrackingConfidence(0.35f)
                .build()
            GestureRecognizer.createFromOptions(context, options).also { recognizer = it }
        } catch (e: Throwable) {
            initError = e.toString()
            Log.e(TAG, "could not load gesture model", e)
            null
        }
    }

    /** Loads the model and runs it once, so the first real check is fast. */
    private fun warmUp(): Map<String, Any?> {
        val start = System.currentTimeMillis()
        val rec = ensureRecognizer() ?: return mapOf("error" to (initError ?: "no model"))
        return try {
            val blank = Bitmap.createBitmap(CROP_PIXELS, CROP_PIXELS, Bitmap.Config.ARGB_8888)
            rec.recognize(BitmapImageBuilder(blank).build())
            blank.recycle()
            val ms = System.currentTimeMillis() - start
            Log.i(TAG, "gesture model ready in $ms ms")
            mapOf("ok" to true, "ms" to ms)
        } catch (e: Throwable) {
            Log.e(TAG, "warm-up failed", e)
            mapOf("error" to e.toString())
        }
    }

    /**
     * Arguments: bytes (NV21), width, height, bytesPerRow, rotation (degrees
     * the frame must be turned clockwise to be upright) and the crop square
     * in upright coordinates: cx, cy, size.
     */
    private fun recognize(call: MethodCall): Map<String, Any?> {
        val rec = ensureRecognizer() ?: return mapOf("error" to (initError ?: "no model"))
        val bytes = call.argument<ByteArray>("bytes")!!
        val w = call.argument<Int>("width")!!
        val h = call.argument<Int>("height")!!
        val stride = call.argument<Int>("bytesPerRow") ?: w
        val rotation = call.argument<Int>("rotation") ?: 0
        val cx = call.argument<Double>("cx")!!
        val cy = call.argument<Double>("cy")!!
        val size = call.argument<Double>("size")!!

        // Upright crop square -> rectangle in the sensor frame.
        val half = size / 2
        val (ax, ay) = toSensor(cx - half, cy - half, w, h, rotation)
        val (bx, by) = toSensor(cx + half, cy + half, w, h, rotation)
        val rect = Rect(
            evenFloor(max(0.0, min(ax, bx))),
            evenFloor(max(0.0, min(ay, by))),
            min(w, max(ax, bx).roundToInt()),
            min(h, max(ay, by).roundToInt()),
        )
        if (rect.width() < 16 || rect.height() < 16) return mapOf("hands" to 0)

        val jpeg = ByteArrayOutputStream()
        YuvImage(bytes, ImageFormat.NV21, w, h, intArrayOf(stride, stride))
            .compressToJpeg(rect, 90, jpeg)
        val raw = BitmapFactory.decodeByteArray(jpeg.toByteArray(), 0, jpeg.size())
            ?: return mapOf("error" to "decode failed")
        // Rotate upright and scale the crop up for the palm detector.
        val scale = CROP_PIXELS.toFloat() / max(raw.width, raw.height)
        val m = Matrix().apply {
            postRotate(rotation.toFloat())
            postScale(scale, scale)
        }
        val upright = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, m, true)
        if (upright !== raw) raw.recycle()

        val out = rec.recognize(BitmapImageBuilder(upright).build())
        upright.recycle()

        val gestures = out.gestures()
        if (gestures.isEmpty()) return mapOf("hands" to 0)
        val top = gestures[0].maxByOrNull { it.score() }
        return mapOf(
            "hands" to gestures.size,
            "gesture" to (top?.categoryName() ?: "None"),
            "score" to (top?.score()?.toDouble() ?: 0.0),
        )
    }

    /** Upright point -> sensor point, for a clockwise [rotation] to upright. */
    private fun toSensor(u: Double, v: Double, w: Int, h: Int, rotation: Int): Pair<Double, Double> =
        when (rotation) {
            90 -> Pair(v, h - u)
            180 -> Pair(w - u, h - v)
            270 -> Pair(w - v, u)
            else -> Pair(u, v)
        }

    private fun evenFloor(x: Double): Int = (x.toInt() / 2) * 2

    fun close() {
        worker.execute {
            recognizer?.close()
            recognizer = null
        }
        worker.shutdown()
    }

    companion object {
        private const val TAG = "BoothHands"
        private const val CROP_PIXELS = 320
    }
}
