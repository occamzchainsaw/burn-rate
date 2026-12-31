package io.github.occamzchainsaw.burnrate

import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** A see-through window over whatever is open. Runs `quickAdd` of lib/main.dart. */
class QuickAddActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName() = "quickAdd"

    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HOST_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "closeQuickAdd" -> {
                        call.arguments<String?>()?.let {
                            Toast.makeText(applicationContext, it, Toast.LENGTH_LONG).show()
                        }
                        result.success(null)
                        finishAndRemoveTask()
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
