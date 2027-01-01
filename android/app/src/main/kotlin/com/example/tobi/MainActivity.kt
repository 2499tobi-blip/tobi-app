package com.example.tobi

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.AlarmClock
import android.provider.ContactsContract
import android.provider.MediaStore
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.view.Display
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

class MainActivity : FlutterActivity(), TextToSpeech.OnInitListener {
    private val channelName = "tobi/voice_player"
    private val micChannelName = "tobi/mic_recorder"
    private val appLauncherChannelName = "tobi/app_launcher"
    private val deviceControlChannelName = "tobi/device_control"
    private val micPermissionRequestCode = 9412
    private var methodChannel: MethodChannel? = null
    private var deviceControlChannel: MethodChannel? = null
    private var mediaPlayer: MediaPlayer? = null
    private var mediaRecorder: MediaRecorder? = null
    private var recordedMicFile: File? = null
    private var pendingMicStartResult: MethodChannel.Result? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var pendingSpeak: (() -> Unit)? = null

    private var adaptiveMinHz: Float = 30f
    private var adaptiveMaxHz: Float = 120f

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        enableHighRefreshRate()
    }

    private fun enableHighRefreshRate() {
        val info = applyRefreshRateTarget(30f, 120f, true)
        val minAvail = (info["minRate"] as? Double)?.toFloat() ?: 60f
        val maxAvail = (info["maxRate"] as? Double)?.toFloat() ?: 60f
        adaptiveMinHz = minAvail.coerceIn(30f, 120f)
        adaptiveMaxHz = maxAvail.coerceIn(adaptiveMinHz, 120f)
    }

    @Suppress("DEPRECATION")
    private fun getActiveDisplay(): Display? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            windowManager.defaultDisplay
        }
    }

    private fun hardwareModelName(): String {
        val mfg = Build.MANUFACTURER?.trim().orEmpty()
        val model = Build.MODEL?.trim().orEmpty()
        if (mfg.isEmpty()) return model.ifEmpty { "Android" }
        if (model.startsWith(mfg, ignoreCase = true)) return model
        return "$mfg $model".trim()
    }

    @Suppress("DEPRECATION")
    private fun applyRefreshRateTarget(
        minHz: Float,
        maxHz: Float,
        preferHigh: Boolean,
    ): Map<String, Any> {
        val deviceName = hardwareModelName()
        val activeDisplay = getActiveDisplay() ?: return mapOf(
            "deviceModel" to deviceName,
            "supportedRates" to listOf(60.0),
            "minRate" to 60.0,
            "maxRate" to 60.0,
            "currentRate" to 60.0,
        )
        val modes = activeDisplay.supportedModes
        if (modes.isEmpty()) {
            return mapOf(
                "deviceModel" to deviceName,
                "supportedRates" to listOf(60.0),
                "minRate" to 60.0,
                "maxRate" to 60.0,
                "currentRate" to 60.0,
            )
        }
        var maxArea = 0
        for (m in modes) {
            val area = m.physicalWidth * m.physicalHeight
            if (area > maxArea) maxArea = area
        }
        val nativeModes = modes.filter { it.physicalWidth * it.physicalHeight == maxArea }
        val minAvail = (nativeModes.minOfOrNull { it.refreshRate } ?: 60f).coerceIn(30f, 120f)
        val maxAvail = (nativeModes.maxOfOrNull { it.refreshRate } ?: 60f).coerceIn(minAvail, 120f)
        adaptiveMinHz = minHz.coerceIn(minAvail, maxAvail)
        adaptiveMaxHz = maxHz.coerceIn(adaptiveMinHz, maxAvail)
        val inRange = nativeModes.filter {
            it.refreshRate >= adaptiveMinHz - 0.5f && it.refreshRate <= adaptiveMaxHz + 0.5f
        }
        val pool = if (inRange.isNotEmpty()) inRange else nativeModes
        val chosen = if (preferHigh) {
            pool.maxByOrNull { it.refreshRate } ?: modes[0]
        } else {
            pool.minByOrNull { it.refreshRate } ?: modes[0]
        }
        try {
            val params: WindowManager.LayoutParams = window.attributes
            params.preferredDisplayModeId = chosen.modeId
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                params.preferredRefreshRate = chosen.refreshRate
            }
            window.attributes = params
        } catch (_: Throwable) {
            // Keep platform refresh rate if device restricts display mode overrides.
        }
        return mapOf(
            "deviceModel" to deviceName,
            "supportedRates" to nativeModes.map { it.refreshRate.toDouble() }.distinct().sorted(),
            "minRate" to minAvail.toDouble(),
            "maxRate" to maxAvail.toDouble(),
            "currentRate" to chosen.refreshRate.toDouble(),
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "playAudioBytes" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val rate = call.argument<Double>("rate") ?: 1.0
                    if (bytes == null || bytes.isEmpty()) {
                        result.error("invalid-args", "Audio bytes are required", null)
                    } else {
                        playWavBytes(bytes, rate, result)
                    }
                }
                "speakFallback" -> {
                    val text = call.argument<String>("text") ?: ""
                    val language = call.argument<String>("language") ?: "ar-SA"
                    val pitch = call.argument<Double>("pitch") ?: 1.0
                    val rate = call.argument<Double>("rate") ?: 1.0
                    val preferFemale = call.argument<Boolean>("preferFemale") ?: false
                    speakFallback(text, language, pitch, rate, preferFemale, result)
                }
                "stop" -> {
                    stopAll()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        val micChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, micChannelName)
        micChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startRecording" -> handleStartMicRecording(result)
                "stopRecording" -> {
                    try {
                        val payload = stopMicRecordingInternal()
                        result.success(payload)
                    } catch (e: Exception) {
                        result.error("mic-stop-error", e.message, null)
                    }
                }
                "cancelRecording" -> {
                    cancelMicRecordingInternal()
                    result.success(null)
                }
                "getAmplitude" -> {
                    val amp = try {
                        val max = mediaRecorder?.maxAmplitude ?: 0
                        (max / 18000.0).coerceIn(0.0, 1.0)
                    } catch (_: Exception) {
                        0.0
                    }
                    result.success(amp)
                }
                else -> result.notImplemented()
            }
        }

        val displayChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tobi/display_rate")
        displayChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getDisplayInfo" -> result.success(applyRefreshRateTarget(adaptiveMinHz, adaptiveMaxHz, true))
                "setRefreshProfile" -> {
                    val minHz = (call.argument<Double>("minHz") ?: 30.0).toFloat()
                    val maxHz = (call.argument<Double>("maxHz") ?: 120.0).toFloat()
                    val active = call.argument<Boolean>("active") ?: true
                    result.success(applyRefreshRateTarget(minHz, maxHz, active))
                }
                else -> result.notImplemented()
            }
        }
        val launcherChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, appLauncherChannelName)
        launcherChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "openApp" -> {
                    val id = call.argument<String>("id") ?: ""
                    val packages = call.argument<List<String>>("packages") ?: emptyList()
                    val target = call.argument<String>("target") ?: ""
                    val url = call.argument<String>("url")
                    val contactName = call.argument<String>("contactName") ?: ""
                    val phone = call.argument<String>("phone") ?: ""
                    val prefillText = call.argument<String>("prefillText") ?: ""
                    result.success(
                        launchAndroidAppOrUrl(
                            id = id,
                            packages = packages,
                            target = target,
                            url = url,
                            contactName = contactName,
                            phone = phone,
                            prefillText = prefillText,
                        )
                    )
                }
                "shareWhatsApp" -> {
                    val phone = call.argument<String>("phone") ?: ""
                    val text = call.argument<String>("text") ?: ""
                    val imageBytes = call.argument<ByteArray>("imageBytes")
                    result.success(shareFeedbackToWhatsApp(phone, text, imageBytes))
                }
                "shareEmail" -> {
                    val email = call.argument<String>("email") ?: ""
                    val subject = call.argument<String>("subject") ?: ""
                    val text = call.argument<String>("text") ?: ""
                    val imageBytes = call.argument<ByteArray>("imageBytes")
                    result.success(shareFeedbackToEmail(email, subject, text, imageBytes))
                }
                else -> result.notImplemented()
            }
        }

        val devChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deviceControlChannelName)
        deviceControlChannel = devChannel
        devChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setAlarm" -> {
                    val hour = call.argument<Int>("hour") ?: 7
                    val minute = call.argument<Int>("minute") ?: 0
                    val label = call.argument<String>("label") ?: "منبه توبي"
                    result.success(setSystemAlarm(hour, minute, label))
                }
                "setTimer" -> {
                    val seconds = call.argument<Int>("seconds") ?: 60
                    val label = call.argument<String>("label") ?: "مؤقت توبي"
                    result.success(setSystemTimer(seconds, label))
                }
                "deviceControl" -> {
                    val cmd = call.argument<String>("command") ?: ""
                    result.success(runDeviceControl(cmd))
                }
                "readScreenContext" -> {
                    val txt = TobiAccessibilityService.instance?.readVisibleScreenText() ?: ""
                    result.success(txt)
                }
                "requestOverlayPermission" -> {
                    if (Settings.canDrawOverlays(this)) {
                        startTobiService(TobiOverlayService::class.java)
                        result.success(true)
                    } else {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                        startActivity(intent)
                        result.success(false)
                    }
                }
                "openAccessibilitySettings" -> {
                    val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success(true)
                }
                "startOverlayOrb" -> {
                    if (Settings.canDrawOverlays(this)) {
                        startTobiService(TobiOverlayService::class.java)
                    }
                    result.success(Settings.canDrawOverlays(this))
                }
                "stopOverlayOrb" -> {
                    stopService(Intent(this, TobiOverlayService::class.java))
                    result.success(null)
                }
                "startWakeService" -> {
                    val granted = ContextCompat.checkSelfPermission(
                        this,
                        Manifest.permission.RECORD_AUDIO
                    ) == PackageManager.PERMISSION_GRANTED
                    if (granted) {
                        startTobiService(TobiWakeService::class.java)
                        result.success(true)
                    } else {
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.RECORD_AUDIO),
                            micPermissionRequestCode
                        )
                        result.success(false)
                    }
                }
                "stopWakeService" -> {
                    stopService(Intent(this, TobiWakeService::class.java))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val wakeCmd = intent.getStringExtra("wake_command")
        if (wakeCmd != null) {
            deviceControlChannel?.invokeMethod("onWakeDetected", wakeCmd)
        }
    }

    private fun startTobiService(cls: Class<*>) {
        val svcIntent = Intent(this, cls)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(svcIntent)
        } else {
            startService(svcIntent)
        }
    }

    private fun setSystemAlarm(hour: Int, minute: Int, label: String): Map<String, Any> {
        return try {
            val intent = Intent(AlarmClock.ACTION_SET_ALARM).apply {
                putExtra(AlarmClock.EXTRA_HOUR, hour.coerceIn(0, 23))
                putExtra(AlarmClock.EXTRA_MINUTES, minute.coerceIn(0, 59))
                putExtra(AlarmClock.EXTRA_MESSAGE, label)
                putExtra(AlarmClock.EXTRA_SKIP_UI, true)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            mapOf("success" to true, "message" to "تم ضبط المنبه على ${hour.toString().padStart(2, '0')}:${minute.toString().padStart(2, '0')} بنجاح.")
        } catch (e: Exception) {
            mapOf("success" to false, "message" to "تعذر فتح تطبيق المنبه: ${e.message}")
        }
    }

    private fun setSystemTimer(seconds: Int, label: String): Map<String, Any> {
        return try {
            val intent = Intent(AlarmClock.ACTION_SET_TIMER).apply {
                putExtra(AlarmClock.EXTRA_LENGTH, seconds.coerceAtLeast(1))
                putExtra(AlarmClock.EXTRA_MESSAGE, label)
                putExtra(AlarmClock.EXTRA_SKIP_UI, true)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            mapOf("success" to true, "message" to "تم ضبط المؤقت لمدة $seconds ثانية.")
        } catch (e: Exception) {
            mapOf("success" to false, "message" to "تعذر ضبط المؤقت: ${e.message}")
        }
    }

    private fun runDeviceControl(command: String): Map<String, Any> {
        val audioManager = getSystemService(AUDIO_SERVICE) as AudioManager
        when (command) {
            "volume_up" -> {
                audioManager.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_RAISE, AudioManager.FLAG_SHOW_UI)
                return mapOf("success" to true, "message" to "تم رفع الصوت.")
            }
            "volume_down" -> {
                audioManager.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI)
                return mapOf("success" to true, "message" to "تم خفض الصوت.")
            }
            "volume_mute" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    audioManager.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_MUTE, AudioManager.FLAG_SHOW_UI)
                }
                return mapOf("success" to true, "message" to "تم كتم الصوت.")
            }
        }
        val acc = TobiAccessibilityService.instance
        if (acc == null) {
            return mapOf(
                "success" to false,
                "message" to "لتنفيذ ($command) في أي تطبيق مثل فيسبوك، فعّل خدمة «تحكم توبي لايف» من إعدادات إمكانية الوصول."
            )
        }
        val (ok, msg) = acc.executeCommand(command)
        return mapOf("success" to ok, "message" to msg)
    }

    private fun lookupContactPhone(contactName: String): String? {
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_CONTACTS,
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted || contactName.isBlank()) return null
        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.NUMBER,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
        )
        return try {
            contentResolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                projection,
                "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} LIKE ?",
                arrayOf("%${contactName.trim()}%"),
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun launchAndroidAppOrUrl(
        id: String,
        packages: List<String>,
        target: String,
        url: String?,
        contactName: String = "",
        phone: String = "",
        prefillText: String = "",
    ): Map<String, Any> {
        val pm = applicationContext.packageManager

        if (id == "whatsapp_chat") {
            var resolvedPhone = phone.filter { it.isDigit() }
            if (resolvedPhone.isEmpty() && contactName.isNotBlank()) {
                val found = lookupContactPhone(contactName)
                if (!found.isNullOrBlank()) {
                    var digits = found.filter { it.isDigit() }
                    if (digits.startsWith("00")) {
                        digits = digits.drop(2)
                    } else if (digits.length == 10 && (digits.startsWith("09") || digits.startsWith("01"))) {
                        digits = "249${digits.drop(1)}"
                    }
                    resolvedPhone = digits
                }
            }
            if (resolvedPhone.isNotEmpty()) {
                val waUri = Uri.parse(
                    "https://wa.me/$resolvedPhone" +
                        if (prefillText.isNotBlank()) "?text=${Uri.encode(prefillText)}" else ""
                )
                for (pkg in listOf("com.whatsapp", "com.whatsapp.w4b")) {
                    val direct = Intent(Intent.ACTION_VIEW, waUri).apply {
                        setPackage(pkg)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    if (direct.resolveActivity(pm) != null) {
                        startActivity(direct)
                        val who = if (contactName.isNotBlank()) contactName else resolvedPhone
                        return mapOf("launched" to true, "message" to "تم فتح محادثة «$who» في واتساب مباشرة.")
                    }
                }
                startActivity(Intent(Intent.ACTION_VIEW, waUri).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                })
                return mapOf("launched" to true, "message" to "تم فتح محادثة واتساب مباشرة.")
            }

            // Open WhatsApp native contact chooser with message pre-filled
            val msg = prefillText.ifBlank {
                if (contactName.isNotBlank()) "السلام عليكم يا $contactName" else ""
            }
            if (msg.isNotBlank()) {
                for (pkg in listOf("com.whatsapp", "com.whatsapp.w4b")) {
                    val sendIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        setPackage(pkg)
                        putExtra(Intent.EXTRA_TEXT, msg)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    if (sendIntent.resolveActivity(pm) != null) {
                        startActivity(sendIntent)
                        val who = if (contactName.isNotBlank()) contactName else "المستلم"
                        return mapOf(
                            "launched" to true,
                            "message" to "تم فتح واتساب — اختر «$who» للإرسال الفوري."
                        )
                    }
                }
            }
        }

        for (pkg in packages) {
            val intent = pm.getLaunchIntentForPackage(pkg)
            if (intent != null) {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
                return mapOf("launched" to true, "message" to "تم فتح التطبيق على جوالك.")
            }
        }

        when (id) {
            "camera" -> {
                val cam = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (cam.resolveActivity(pm) != null) {
                    startActivity(cam)
                    return mapOf("launched" to true, "message" to "تم فتح الكاميرا.")
                }
            }
            "settings" -> {
                val st = Intent(Settings.ACTION_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(st)
                return mapOf("launched" to true, "message" to "تم فتح الإعدادات.")
            }
            "phone" -> {
                val dial = Intent(Intent.ACTION_DIAL).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(dial)
                return mapOf("launched" to true, "message" to "تم فتح تطبيق الاتصال.")
            }
            "clock" -> {
                val clk = Intent(AlarmClock.ACTION_SHOW_ALARMS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (clk.resolveActivity(pm) != null) {
                    startActivity(clk)
                    return mapOf("launched" to true, "message" to "تم فتح الساعة والمنبه.")
                }
            }
        }

        val normalizedTarget = target.trim().lowercase(Locale.ROOT)
        if (normalizedTarget.isNotEmpty()) {
            val launcherIntent = Intent(Intent.ACTION_MAIN, null).apply {
                addCategory(Intent.CATEGORY_LAUNCHER)
            }
            val apps = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.queryIntentActivities(
                    launcherIntent,
                    PackageManager.ResolveInfoFlags.of(0L)
                )
            } else {
                @Suppress("DEPRECATION")
                pm.queryIntentActivities(launcherIntent, 0)
            }
            val matched = apps.firstOrNull { info ->
                val label = info.loadLabel(pm).toString().lowercase(Locale.ROOT)
                val pkgName = info.activityInfo.packageName.lowercase(Locale.ROOT)
                label.contains(normalizedTarget) || pkgName.contains(normalizedTarget)
            }
            if (matched != null) {
                val launch = pm.getLaunchIntentForPackage(matched.activityInfo.packageName)
                if (launch != null) {
                    launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(launch)
                    val appLabel = matched.loadLabel(pm).toString()
                    return mapOf("launched" to true, "message" to "تم فتح $appLabel على جوالك.")
                }
            }
        }

        if (!url.isNullOrBlank()) {
            val parsed = Uri.parse(url)
            val scheme = parsed.scheme?.lowercase(Locale.ROOT)
            if (scheme == "https" || scheme == "http" || scheme == "mailto") {
                val browserIntent = Intent(Intent.ACTION_VIEW, parsed).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(browserIntent)
                return mapOf("launched" to true, "message" to "تم الفتح بنجاح.")
            }
        }

        return mapOf("launched" to false, "message" to "ما لقيت التطبيق ده مثبت على الجهاز.")
    }

    private fun shareFeedbackToWhatsApp(
        phone: String,
        text: String,
        imageBytes: ByteArray?,
    ): Boolean {
        val digits = phone.filter { it.isDigit() }
        if (imageBytes != null && imageBytes.isNotEmpty()) {
            try {
                val shareDir = File(cacheDir, "share").apply { mkdirs() }
                val imageFile = File(shareDir, "tobi_official_letter.png")
                imageFile.writeBytes(imageBytes)
                val uri = FileProvider.getUriForFile(
                    this,
                    "${applicationContext.packageName}.fileprovider",
                    imageFile,
                )
                val baseIntent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    if (text.isNotBlank()) putExtra(Intent.EXTRA_TEXT, text)
                    if (digits.isNotBlank()) putExtra("jid", "$digits@s.whatsapp.net")
                    addFlags(
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_ACTIVITY_NEW_TASK,
                    )
                }
                val pm = applicationContext.packageManager
                for (pkg in listOf("com.whatsapp", "com.whatsapp.w4b")) {
                    val targeted = Intent(baseIntent).setPackage(pkg)
                    if (targeted.resolveActivity(pm) != null) {
                        startActivity(targeted)
                        return true
                    }
                }
                val chooser = Intent.createChooser(baseIntent, "إرسال عبر واتساب").apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(chooser)
                return true
            } catch (_: Throwable) {
                // Fall back cleanly to wa.me deep link if FileProvider share is unavailable.
            }
        }
        val waUrl = if (digits.isNotBlank()) {
            "https://wa.me/$digits?text=${Uri.encode(text)}"
        } else {
            return false
        }
        return try {
            val viewIntent = Intent(Intent.ACTION_VIEW, Uri.parse(waUrl)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(viewIntent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun shareFeedbackToEmail(
        email: String,
        subject: String,
        text: String,
        imageBytes: ByteArray?,
    ): Boolean {
        val cleanEmail = email.trim()
        if (imageBytes != null && imageBytes.isNotEmpty()) {
            try {
                val shareDir = File(cacheDir, "share").apply { mkdirs() }
                val imageFile = File(shareDir, "tobi_official_letter.png")
                imageFile.writeBytes(imageBytes)
                val uri = FileProvider.getUriForFile(
                    this,
                    "${applicationContext.packageName}.fileprovider",
                    imageFile,
                )
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    if (cleanEmail.isNotBlank()) {
                        putExtra(Intent.EXTRA_EMAIL, arrayOf(cleanEmail))
                    }
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                    putExtra(Intent.EXTRA_TEXT, text)
                    putExtra(Intent.EXTRA_STREAM, uri)
                    addFlags(
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_ACTIVITY_NEW_TASK,
                    )
                }
                val pm = applicationContext.packageManager
                val gmIntent = Intent(intent).setPackage("com.google.android.gm")
                if (gmIntent.resolveActivity(pm) != null) {
                    startActivity(gmIntent)
                    return true
                }
                val chooser = Intent.createChooser(intent, "إرسال عبر البريد الإلكتروني").apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(chooser)
                return true
            } catch (_: Throwable) {
                // Fall back to mailto link below.
            }
        }
        val mailUri = Uri.parse(
            "mailto:${Uri.encode(cleanEmail)}?subject=${Uri.encode(subject)}&body=${Uri.encode(text)}",
        )
        return try {
            val viewIntent = Intent(Intent.ACTION_VIEW, mailUri).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(viewIntent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun handleStartMicRecording(result: MethodChannel.Result) {
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            pendingMicStartResult?.error("mic-cancelled", "Replaced by new mic request", null)
            pendingMicStartResult = result
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.RECORD_AUDIO),
                micPermissionRequestCode
            )
            return
        }
        startMicRecorderNow(result)
    }

    @Suppress("DEPRECATION")
    private fun startMicRecorderNow(result: MethodChannel.Result) {
        cancelMicRecordingInternal()
        try {
            val outFile = File(cacheDir, "tobi_mic.m4a")
            if (outFile.exists()) outFile.delete()
            val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(this)
            } else {
                MediaRecorder()
            }
            recorder.apply {
                setAudioSource(MediaRecorder.AudioSource.VOICE_RECOGNITION)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setAudioChannels(1)
                setAudioSamplingRate(44100)
                setAudioEncodingBitRate(128000)
                setOutputFile(outFile.absolutePath)
                prepare()
                start()
            }
            mediaRecorder = recorder
            recordedMicFile = outFile
            result.success(null)
        } catch (e: Exception) {
            cancelMicRecordingInternal()
            result.error("mic-start-error", e.message, null)
        }
    }

    private fun stopMicRecordingInternal(): Map<String, Any>? {
        val recorder = mediaRecorder
        mediaRecorder = null
        val file = recordedMicFile
        recordedMicFile = null
        if (recorder != null) {
            try {
                recorder.stop()
            } catch (_: Exception) {}
            try {
                recorder.release()
            } catch (_: Exception) {}
        }
        if (file == null || !file.exists() || file.length() == 0L) {
            return null
        }
        val bytes = file.readBytes()
        file.delete()
        return mapOf("bytes" to bytes, "filename" to "voice.m4a")
    }

    private fun cancelMicRecordingInternal() {
        val recorder = mediaRecorder
        mediaRecorder = null
        if (recorder != null) {
            try {
                recorder.stop()
            } catch (_: Exception) {}
            try {
                recorder.release()
            } catch (_: Exception) {}
        }
        recordedMicFile?.delete()
        recordedMicFile = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == micPermissionRequestCode) {
            val pending = pendingMicStartResult
            pendingMicStartResult = null
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (pending != null) {
                if (granted) {
                    startMicRecorderNow(pending)
                } else {
                    pending.error("mic-permission-denied", "يجب السماح بصلاحية الميكروفون للتسجيل.", null)
                }
            }
        }
    }

    private fun playWavBytes(bytes: ByteArray, rate: Double, result: MethodChannel.Result) {
        stopAll()
        try {
            val isWav = bytes.size >= 4 &&
                bytes[0] == 'R'.code.toByte() &&
                bytes[1] == 'I'.code.toByte() &&
                bytes[2] == 'F'.code.toByte() &&
                bytes[3] == 'F'.code.toByte()
            val ext = if (isWav) "wav" else "mp3"
            val file = File(cacheDir, "tobi_speech.$ext")
            file.writeBytes(bytes)
            val player = MediaPlayer().apply {
                setDataSource(file.absolutePath)
                prepare()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    val params = playbackParams
                    params.speed = rate.toFloat().coerceIn(0.5f, 2.0f)
                    playbackParams = params
                }
                setOnCompletionListener {
                    notifyComplete()
                }
                setOnErrorListener { _, _, _ ->
                    notifyComplete()
                    true
                }
                start()
            }
            mediaPlayer = player
            result.success(null)
        } catch (e: Exception) {
            result.error("audio-error", e.message, null)
        }
    }

    private fun speakFallback(
        text: String,
        language: String,
        pitch: Double,
        rate: Double,
        preferFemale: Boolean,
        result: MethodChannel.Result
    ) {
        stopAll()
        if (tts == null) {
            pendingSpeak = {
                performTtsSpeak(text, language, pitch, rate, preferFemale)
            }
            tts = TextToSpeech(this, this)
            result.success(null)
            return
        }
        if (!ttsReady) {
            pendingSpeak = {
                performTtsSpeak(text, language, pitch, rate, preferFemale)
            }
            result.success(null)
            return
        }
        performTtsSpeak(text, language, pitch, rate, preferFemale)
        result.success(null)
    }

    private fun performTtsSpeak(
        text: String,
        language: String,
        pitch: Double,
        rate: Double,
        preferFemale: Boolean
    ) {
        val engine = tts ?: return
        val locale = Locale.forLanguageTag(language)
        engine.language = locale
        engine.setPitch(pitch.toFloat().coerceIn(0.5f, 1.8f))
        engine.setSpeechRate(rate.toFloat().coerceIn(0.5f, 1.8f))

        val matchingVoices = engine.voices?.filter {
            it.locale.language.equals(locale.language, ignoreCase = true)
        }.orEmpty()
        val chosenVoice = matchingVoices.firstOrNull { voice ->
            val name = voice.name.lowercase(Locale.ROOT)
            if (preferFemale) {
                name.contains("f") || name.contains("female")
            } else {
                name.contains("m") || name.contains("male")
            }
        }
        if (chosenVoice != null) {
            engine.voice = chosenVoice
        }

        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {}
            override fun onDone(utteranceId: String?) {
                runOnUiThread { notifyComplete() }
            }
            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                runOnUiThread { notifyComplete() }
            }
        })
        engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "tobi-tts-${System.currentTimeMillis()}")
    }

    override fun onInit(status: Int) {
        ttsReady = status == TextToSpeech.SUCCESS
        if (ttsReady) {
            pendingSpeak?.invoke()
        } else {
            notifyComplete()
        }
        pendingSpeak = null
    }

    private fun stopAll() {
        mediaPlayer?.let {
            try {
                if (it.isPlaying) it.stop()
            } catch (_: Exception) {}
            try {
                it.release()
            } catch (_: Exception) {}
        }
        mediaPlayer = null
        tts?.stop()
    }

    private fun notifyComplete() {
        methodChannel?.invokeMethod("onPlaybackComplete", null)
    }

    override fun onDestroy() {
        cancelMicRecordingInternal()
        stopAll()
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }
}
