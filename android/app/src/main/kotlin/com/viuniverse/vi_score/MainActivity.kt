package com.viuniverse.vi_score

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vi_score/listening")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> try {
                        startListeningService()
                        result.success(null)
                    } catch (e: RuntimeException) {
                        // Android từ chối khi app đang ở nền hoặc thiếu quyền micro.
                        result.error("start_failed", e.message, null)
                    }
                    "stop" -> {
                        stopListeningService()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        // Dart dừng cùng activity, nên không còn ai xử lý âm thanh.
        if (isFinishing) stopListeningService()
        super.onDestroy()
    }

    private fun startListeningService() {
        val intent = Intent(this, ListeningService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
        // Vẫn nghe được nếu bị từ chối, chỉ là không hiện thông báo.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST)
        }
    }

    private fun stopListeningService() {
        stopService(Intent(this, ListeningService::class.java))
    }

    private companion object {
        const val NOTIFICATION_REQUEST = 7001
    }
}
