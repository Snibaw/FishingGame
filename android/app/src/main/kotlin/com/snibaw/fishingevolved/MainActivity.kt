package com.snibaw.fishingevolved

import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.core.content.FileProvider
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.install.model.UpdateAvailability
import com.google.android.play.core.review.ReviewManagerFactory
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fishing/push").setMethodCallHandler { call, result ->
            when (call.method) {
                "token" -> Push.token(applicationContext) { result.success(it) }
                "opened" -> result.success(opened())
                "allowed" -> result.success(
                    Build.VERSION.SDK_INT < 24 || getSystemService(NotificationManager::class.java).areNotificationsEnabled(),
                )
                "settings" -> {
                    openNotificationSettings()
                    result.success(null)
                }
                "watch" -> {
                    MailCheck.watch(
                        applicationContext, call.argument<String>("url") ?: "", call.argument<String>("session") ?: "",
                        call.argument<Boolean>("team") == true, call.argument<Boolean>("dm") == true, call.argument<String>("lang") ?: "fr",
                    )
                    result.success(null)
                }
                "flag" -> {
                    (call.arguments as? ByteArray)?.let { runCatching { Push.keepFlag(applicationContext, it) } }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // Jeu venu du Play Store : vérification de mise à jour et demande d'avis intégrée (lib/state/updates.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fishing/play").setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> AppUpdateManagerFactory.create(applicationContext).appUpdateInfo
                    .addOnSuccessListener {
                        val there = it.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE
                        result.success(if (there) it.availableVersionCode() else 0)
                    }
                    .addOnFailureListener { result.error("play", it.message, null) }
                "review" -> {
                    val manager = ReviewManagerFactory.create(this)
                    manager.requestReviewFlow().addOnCompleteListener { task ->
                        if (task.isSuccessful) {
                            manager.launchReviewFlow(this, task.result)
                                .addOnCompleteListener { result.success(true) }
                        } else {
                            result.success(false)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Partage d'une image PNG (carte de résumé de plongée).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fishing/share").setMethodCallHandler { call, result ->
            when (call.method) {
                "image" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val text = call.argument<String>("text") ?: ""
                    if (bytes == null) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    runCatching {
                        val dir = File(cacheDir, "share").apply { mkdirs() }
                        val file = File(dir, "fishing_evolved_plongee.png")
                        file.writeBytes(bytes)
                        val uri = FileProvider.getUriForFile(this, "$packageName.share", file)
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "image/png"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            if (text.isNotEmpty()) putExtra(Intent.EXTRA_TEXT, text)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(Intent.createChooser(intent, "Partager"))
                        result.success(true)
                    }.onFailure { result.success(false) }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fishing/plantage").setMethodCallHandler { call, result ->
            when (call.method) {
                "journal" -> {
                    call.argument<String>("short")?.let { CrashLog.note(this, it) }
                    CrashLog.keep(applicationContext, call.argument<String>("text") ?: "")
                    result.success(null)
                }
                "exits" -> {
                    val since = (call.arguments as Number).toLong()
                    thread {
                        val exits = runCatching { CrashLog.exits(applicationContext, since) }.getOrDefault(emptyList())
                        runOnUiThread { result.success(exits) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    // La page « Notifications » du jeu dans les réglages du téléphone (sa fiche, avant Android 8).
    private fun openNotificationSettings() {
        val page = if (Build.VERSION.SDK_INT >= 26) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        }
        runCatching { startActivity(page) }
    }

    // La notification touchée, rendue une seule fois au jeu.
    private fun opened(): Map<String, String>? {
        val kind = intent?.getStringExtra("push") ?: return null
        // Rouvert depuis les applis récentes : la notification date d'une autre fois.
        val old = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        val from = intent.getStringExtra("from") ?: ""
        intent.removeExtra("push")
        return if (old) null else mapOf("k" to kind, "from" to from)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        Push.visible = true
        MailCheck.onScreen(this)
        Push.clear(this)
    }

    override fun onPause() {
        Push.visible = false
        MailCheck.onScreen(this)
        super.onPause()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestFastestDisplay()
    }

    // Beaucoup de téléphones à 90 ou 120 Hz limitent une appli à 60 images par seconde tant qu'elle ne demande rien.
    private fun requestFastestDisplay() {
        // Réglage « Fluidité maximale » coupé (lib/game/feel.dart) : l'écran garde son rythme.
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        if (prefs.getLong("flutter.reglage_fps", 60L) < 60L) return
        @Suppress("DEPRECATION")
        val display = windowManager.defaultDisplay
        val now = display.mode
        val best = display.supportedModes
            .filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight }
            .maxByOrNull { it.refreshRate } ?: return
        window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
    }
}
