package com.safez.app.safez_app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Timer
import java.util.TimerTask

class MainActivity : FlutterActivity() {
    private val CHANNEL = "safez/alarm"
    private var ringtone: Ringtone? = null
    private var toneGenerator: ToneGenerator? = null
    private var vibrator: Vibrator? = null
    private var pulseTimer: Timer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vibratorManager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vibratorManager?.defaultVibrator ?: (@Suppress("DEPRECATION") getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator)
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "startAlarm" -> {
                    val soundType = call.argument<String>("soundType") ?: "siren"
                    val vibration = call.argument<Boolean>("vibration") ?: true
                    startAlarm(soundType, vibration)
                    result.success(true)
                }
                "stopAlarm" -> {
                    stopAlarm()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startAlarm(soundType: String, vibration: Boolean) {
        stopAlarm()

        // 1. Repeating hardware vibration (only if enabled)
        if (vibration && vibrator != null && vibrator!!.hasVibrator()) {
            val pattern = when (soundType) {
                "staccato" -> longArrayOf(0, 140, 140)
                "pulse" -> longArrayOf(0, 450, 300)
                else -> longArrayOf(0, 400, 150) // siren
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator?.vibrate(VibrationEffect.createWaveform(pattern, 0)) // 0 = repeat continuously
                } else {
                    @Suppress("DEPRECATION")
                    vibrator?.vibrate(pattern, 0)
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }

        // 2. Audible alarm sound played via ALARM audio stream
        try {
            when (soundType) {
                "staccato" -> {
                    try {
                        toneGenerator = ToneGenerator(AudioManager.STREAM_ALARM, 100)
                    } catch (_: Exception) {
                        toneGenerator = ToneGenerator(AudioManager.STREAM_MUSIC, 100)
                    }
                    pulseTimer = Timer()
                    pulseTimer?.scheduleAtFixedRate(object : TimerTask() {
                        override fun run() {
                            try {
                                toneGenerator?.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 140)
                            } catch (_: Exception) {}
                        }
                    }, 0, 280)
                }
                "pulse" -> {
                    try {
                        toneGenerator = ToneGenerator(AudioManager.STREAM_ALARM, 100)
                    } catch (_: Exception) {
                        toneGenerator = ToneGenerator(AudioManager.STREAM_MUSIC, 100)
                    }
                    pulseTimer = Timer()
                    pulseTimer?.scheduleAtFixedRate(object : TimerTask() {
                        override fun run() {
                            try {
                                toneGenerator?.startTone(ToneGenerator.TONE_CDMA_EMERGENCY_RINGBACK, 420)
                            } catch (_: Exception) {}
                        }
                    }, 0, 750)
                }
                else -> {
                    // Siren: System alarm ringtone set to USAGE_ALARM
                    val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                        ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                        ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)

                    if (alarmUri != null) {
                        ringtone = RingtoneManager.getRingtone(applicationContext, alarmUri)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            ringtone?.isLooping = true
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                            ringtone?.audioAttributes = AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_ALARM)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build()
                        }
                        ringtone?.play()

                        // Watchdog timer to re-trigger if ringtone stops or device doesn't support isLooping
                        pulseTimer = Timer()
                        pulseTimer?.scheduleAtFixedRate(object : TimerTask() {
                            override fun run() {
                                try {
                                    if (ringtone != null && !ringtone!!.isPlaying) {
                                        ringtone?.play()
                                    }
                                } catch (_: Exception) {}
                            }
                        }, 750, 750)
                    } else {
                        toneGenerator = ToneGenerator(AudioManager.STREAM_ALARM, 100)
                        pulseTimer = Timer()
                        pulseTimer?.scheduleAtFixedRate(object : TimerTask() {
                            override fun run() {
                                try {
                                    toneGenerator?.startTone(ToneGenerator.TONE_CDMA_EMERGENCY_RINGBACK, 400)
                                } catch (_: Exception) {}
                            }
                        }, 0, 480)
                    }
                }
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun stopAlarm() {
        try {
            pulseTimer?.cancel()
            pulseTimer = null
        } catch (_: Exception) {}

        try {
            toneGenerator?.stopTone()
            toneGenerator?.release()
            toneGenerator = null
        } catch (_: Exception) {}

        try {
            ringtone?.stop()
            ringtone = null
        } catch (_: Exception) {}

        try {
            vibrator?.cancel()
        } catch (_: Exception) {}
    }

    override fun onDestroy() {
        stopAlarm()
        super.onDestroy()
    }
}
