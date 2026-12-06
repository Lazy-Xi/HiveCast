package icu.lazyxi.hivecast

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ResultReceiver
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "hivecast/android")
        ProjectionStoppedReceiver.notifyFlutter = { streamId ->
            channel.invokeMethod("projectionStopped", streamId)
        }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "settingsDirectory" -> result.success(filesDir.absolutePath)
                "startProjectionService" -> {
                    val ready = object : ResultReceiver(Handler(Looper.getMainLooper())) {
                        override fun onReceiveResult(code: Int, data: Bundle?) {
                            if (code == 1) result.success(null)
                            else result.error("projection", data?.getString("error"), null)
                        }
                    }
                    val intent = Intent(this, ProjectionService::class.java).putExtra("ready", ready)
                    if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
                }
                "stopProjectionService" -> {
                    stopService(Intent(this, ProjectionService::class.java))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(engine: FlutterEngine) {
        ProjectionStoppedReceiver.notifyFlutter = null
        stopService(Intent(this, ProjectionService::class.java))
        super.cleanUpFlutterEngine(engine)
    }
}
