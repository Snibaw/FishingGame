package com.snibaw.fishingevolved

import android.app.ActivityManager
import android.app.ActivityManager.RunningAppProcessInfo
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import java.io.File

// Pourquoi le jeu s'est arrêté la dernière fois (lib/state/crash_report.dart).
object CrashLog {
    private fun javaFile(context: Context) = File(context.filesDir, "plantage.txt")

    // Le dernier écran ou boss signalé par le jeu, écrit avec l'erreur.
    @Volatile
    private var doing = "inconnu"

    // La pile d'une erreur Java, qu'Android ne garde pas de lui-même.
    fun install(context: Context) {
        val file = javaFile(context.applicationContext)
        val next = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            runCatching { file.writeText(describe(thread, error)) }
            next?.uncaughtException(thread, error)
        }
    }

    // La cause d'origine d'abord : c'est elle qui compte si le texte est coupé.
    private fun describe(thread: Thread, error: Throwable): String {
        val causes = generateSequence(error) { it.cause }.take(5).toList().asReversed()
        val trace = causes.joinToString("\n") { cause ->
            "$cause\n" + cause.stackTrace.take(12).joinToString("\n") { "  $it" }
        }
        return "En cours : $doing, fil ${thread.name}\n$trace".take(1600)
    }

    fun note(context: Context, what: String) {
        doing = what
        if (Build.VERSION.SDK_INT < 30) return
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val bytes = what.toByteArray()
        manager.setProcessStateSummary(bytes.copyOf(minOf(bytes.size, 128)))
    }

    // Les arrêts anormaux après [since], du plus récent au plus ancien.
    fun exits(context: Context, since: Long): List<Map<String, Any>> {
        if (Build.VERSION.SDK_INT < 30) return emptyList()
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return manager.getHistoricalProcessExitReasons(context.packageName, 0, 16)
            .filter { it.timestamp > since }
            .mapNotNull { info -> reason(info)?.let { info to it } }
            .take(3)
            .map { (info, reason) ->
                mapOf(
                    "at" to info.timestamp,
                    "reason" to reason,
                    "doing" to (info.processStateSummary?.let { String(it) } ?: "inconnu"),
                    "details" to details(context, info),
                )
            }
    }

    private fun reason(info: ApplicationExitInfo): String? {
        // En arrière-plan, Android ferme des applis tous les jours : ce n'est pas un plantage.
        val visible = info.importance <= RunningAppProcessInfo.IMPORTANCE_VISIBLE
        return when (info.reason) {
            ApplicationExitInfo.REASON_CRASH -> "erreur Java"
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "erreur native"
            ApplicationExitInfo.REASON_ANR -> "jeu bloqué"
            ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "échec au lancement"
            ApplicationExitInfo.REASON_LOW_MEMORY -> if (visible) "mémoire pleine" else null
            ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> if (visible) "trop de ressources" else null
            ApplicationExitInfo.REASON_SIGNALED -> if (visible) "tué par le système (signal ${info.status})" else null
            else -> null
        }
    }

    private fun details(context: Context, info: ApplicationExitInfo): String {
        val head = "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}, " +
            "${info.pss / 1024} Mo (${info.rss / 1024} Mo en tout)\n${info.description ?: ""}\n"
        val java = javaFile(context)
        if (info.reason == ApplicationExitInfo.REASON_CRASH && java.exists() &&
            kotlin.math.abs(java.lastModified() - info.timestamp) < 30_000
        ) {
            return head + java.readText()
        }
        val trace = runCatching { info.traceInputStream?.use { String(it.readBytes(), Charsets.ISO_8859_1) } }.getOrNull()
            ?: return head
        // Un blocage : la pile du fil principal. Une erreur native : un format binaire, dont on garde les mots.
        if (info.reason == ApplicationExitInfo.REASON_ANR) {
            return head + trace.substring(maxOf(0, trace.indexOf("\"main\""))).take(1700)
        }
        val words = Regex("[ -~]{4,}").findAll(trace).map { it.value }.distinct()
        return head + words.joinToString("\n").take(1700)
    }
}
