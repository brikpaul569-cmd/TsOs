package com.trasteosexpress.trasteos_express_frontend

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Vibrator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var ringtone: Ringtone? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "trasteos/offer_alert")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> startAlert()
                    "stop" -> stopAlert()
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
    }

    override fun onDestroy() {
        stopAlert()
        super.onDestroy()
    }

    private val vibrator get() = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator

    /** Rings like a call: it follows the ring volume and stays quiet in silent mode. */
    @Suppress("DEPRECATION")
    private fun startAlert() {
        stopAlert()
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        ringtone = RingtoneManager.getRingtone(this, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE))
            ?.apply {
                audioAttributes = attributes
                play()
            }
        val mode = (getSystemService(Context.AUDIO_SERVICE) as AudioManager).ringerMode
        if (mode != AudioManager.RINGER_MODE_SILENT) {
            vibrator.vibrate(longArrayOf(0, 600, 800), 0, attributes)
        }
    }

    private fun stopAlert() {
        ringtone?.stop()
        ringtone = null
        vibrator.cancel()
    }
}
