package com.ngptechworld.memories

import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        const val CHANNEL = "com.ngptechworld.memories/run_service"
    }

    private var channel: MethodChannel? = null

    /** Opened by «إيقاف» before Dart was listening (cold start): Dart takes it on start. */
    private var pendingStop = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        this.channel = channel
        if (intent?.getBooleanExtra(RunService.EXTRA_STOP_REQUEST, false) == true) {
            pendingStop = true
        }
        val main = Handler(Looper.getMainLooper())
        RunService.onTimeoutListener = {
            main.post { channel.invokeMethod("onTimeout", null) }
        }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val intent = Intent(this, RunService::class.java)
                        .putExtra(RunService.EXTRA_TITLE, call.argument<String>("title"))
                        .putExtra(RunService.EXTRA_BODY, call.argument<String>("body"))
                        .putExtra(
                            RunService.EXTRA_CHANNEL_NAME,
                            call.argument<String>("channelName"),
                        )
                        .putExtra(RunService.EXTRA_STOP_LABEL, call.argument<String>("stopLabel"))
                        .putExtra(
                            RunService.EXTRA_STOPPED_TITLE,
                            call.argument<String>("stoppedTitle"),
                        )
                        .putExtra(
                            RunService.EXTRA_STOPPED_BODY,
                            call.argument<String>("stoppedBody"),
                        )
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    } catch (error: Exception) {
                        // ForegroundServiceStartNotAllowedException (app not in front) and the
                        // like: the run goes on without the service; Dart records it.
                        result.success(false)
                    }
                }
                "update" -> {
                    RunService.current?.update(
                        call.argument<String>("body") ?: "",
                        call.argument<Int>("done") ?: 0,
                        call.argument<Int>("total") ?: 0,
                        call.argument<String>("stoppedBody"),
                    )
                    result.success(true)
                }
                "takeStopRequest" -> {
                    val pending = pendingStop
                    pendingStop = false
                    result.success(pending)
                }
                "stop" -> {
                    stopService(Intent(this, RunService::class.java))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** «إيقاف» on the run notification while the app is alive (singleTop). */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(RunService.EXTRA_STOP_REQUEST, false)) {
            val channel = this.channel
            if (channel != null) {
                channel.invokeMethod("stopRequested", null)
            } else {
                pendingStop = true
            }
        }
    }
}
