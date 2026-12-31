package com.example.tobi

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.content.ContextCompat
import java.util.Locale

class TobiWakeService : Service() {
    private val channelId = "tobi_wake_channel"
    private val notifId = 4422
    private var recognizer: SpeechRecognizer? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var active = false

    private val wakeRegex = Regex(
        "(?:يا\\s*توبي|هي\\s*توبي|hey\\s+tobi|hi\\s+tobi|ok\\s+tobi|wake\\s+up\\s+bixby|hey\\s+bixby|بيكسبي)",
        RegexOption.IGNORE_CASE
    )

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            stopSelf()
            return START_NOT_STICKY
        }
        ensureForegroundNotification()
        if (!active && SpeechRecognizer.isRecognitionAvailable(this)) {
            active = true
            startListeningLoop()
        }
        return START_STICKY
    }

    private fun ensureForegroundNotification() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(NotificationManager::class.java)
            if (nm.getNotificationChannel(channelId) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(
                        channelId,
                        "الإيقاظ الصوتي (Hey Tobi)",
                        NotificationManager.IMPORTANCE_LOW
                    )
                )
            }
        }
        val pi = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notification = builder
            .setContentTitle("توبي ينتظر نداءك")
            .setContentText("قل: يا توبي أو Hey Tobi أو Wake up Bixby")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(pi)
            .setOngoing(true)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            startForeground(notifId, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            startForeground(notifId, notification)
        }
    }

    private fun startListeningLoop() {
        if (!active) return
        mainHandler.post {
            try {
                recognizer?.destroy()
                val sr = SpeechRecognizer.createSpeechRecognizer(this)
                recognizer = sr
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar-SA")
                    putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                }
                sr.setRecognitionListener(object : RecognitionListener {
                    override fun onReadyForSpeech(params: Bundle?) {}
                    override fun onBeginningOfSpeech() {}
                    override fun onRmsChanged(rmsdB: Float) {}
                    override fun onBufferReceived(buffer: ByteArray?) {}
                    override fun onEndOfSpeech() {}
                    override fun onEvent(eventType: Int, params: Bundle?) {}

                    override fun onError(error: Int) {
                        scheduleRestart(600L)
                    }

                    override fun onResults(results: Bundle?) {
                        checkBundle(results)
                        scheduleRestart(350L)
                    }

                    override fun onPartialResults(partialResults: Bundle?) {
                        checkBundle(partialResults)
                    }
                })
                sr.startListening(intent)
            } catch (_: Exception) {
                scheduleRestart(1200L)
            }
        }
    }

    private fun checkBundle(bundle: Bundle?) {
        val list = bundle?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION) ?: return
        for (item in list) {
            val match = wakeRegex.find(item)
            if (match != null) {
                val remainder = item.substring(match.range.last + 1).trim()
                val launch = Intent(this, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    putExtra("wake_command", remainder)
                }
                startActivity(launch)
                break
            }
        }
    }

    private fun scheduleRestart(delayMs: Long) {
        if (!active) return
        mainHandler.postDelayed({ startListeningLoop() }, delayMs)
    }

    override fun onDestroy() {
        active = false
        mainHandler.post {
            recognizer?.destroy()
            recognizer = null
        }
        super.onDestroy()
    }
}
