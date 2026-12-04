package app.phoenixcadet.phoenix

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Secure exam mode for the Flutter side ("phoenix/exam"):
 *  - secure(on): FLAG_SECURE, so screenshots, screen recordings, Circle to
 *    Search and assistants reading the screen get a blank picture.
 *  - pin(on): screen pinning, so the cadet can't switch apps without a
 *    deliberate unpin gesture.
 *  - online(): whether any network that reaches the internet is up.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "phoenix/exam").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "secure" -> {
                        if (call.arguments == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(true)
                    }
                    "pin" -> {
                        // Screen pinning may be refused or need the cadet's OK; never fail the exam over it.
                        try {
                            if (call.arguments == true) startLockTask() else stopLockTask()
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "online" -> result.success(isOnline())
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("exam", e.message, null)
            }
        }
    }

    private fun isOnline(): Boolean {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            // Any network that offers internet counts, not only the default one:
            // airplane mode with Wi-Fi switched back on is still "online".
            for (network in cm.allNetworks) {
                val caps = cm.getNetworkCapabilities(network) ?: continue
                if (caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) return true
            }
            return false
        }
        @Suppress("DEPRECATION")
        return cm.activeNetworkInfo?.isConnected == true
    }
}
