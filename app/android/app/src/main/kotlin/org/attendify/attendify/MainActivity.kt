package org.attendify.attendify

import android.Manifest
import android.content.pm.PackageManager
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var callback: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "attendify/camera")
            .setMethodCallHandler { call, reply ->
                when (call.method) {
                    "openSettings" -> {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null)))
                        reply.success(null)
                    }
                    "request" -> when {
                        checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED ->
                            reply.success(true)
                        callback != null -> reply.error("BUSY", "Camera request in progress", null)
                        else -> {
                            callback = reply
                            requestPermissions(arrayOf(Manifest.permission.CAMERA), 8124)
                        }
                    }
                    else -> reply.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 8124) {
            callback?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            callback = null
        }
    }
}
