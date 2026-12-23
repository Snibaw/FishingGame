package com.snibaw.fishingevolved

import android.app.ActivityManager
import android.app.ActivityManager.RunningAppProcessInfo
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.os.Debug
import android.os.Process
import android.os.SystemClock
import java.io.File
import java.util.concurrent.Executors

// Pourquoi le jeu s'est arrêté la dernière fois (lib/state/crash_report.dart).
object CrashLog {
    // Par lancement du jeu : un journal de bord, et la pile si une erreur Java le ferme. Les cinq derniers gardés.
    private fun files(context: Context, prefix: String) =
        context.filesDir.listFiles { f -> f.name.startsWith(prefix) }.orEmpty().sortedByDescending { it.lastModified() }

    private fun prune(context: Context, prefix: String) = files(context, prefix).drop(5).forEach { it.delete() }

    private val started = SystemClock.elapsedRealtime()
    private val writer = Executors.newSingleThreadExecutor()

    @Volatile
    private var journal = ""

    // Alertes de mémoire envoyées par Android pendant ce lancement, la plus récente d'abord.
    @Volatile
    private var warnings = ""

    // La pile d'une erreur Java, qu'Android ne garde pas de lui-même.
    fun install(context: Context) {
        val next = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            runCatching {
                File(context.filesDir, "plantage-${Process.myPid()}-.txt").writeText(describe(thread, error))
                File(context.filesDir, "journal-${Process.myPid()}-.txt").writeText(snapshot(context))
                prune(context, "plantage-")
            }
            next?.uncaughtException(thread, error)
        }
    }

    // La cause d'origine d'abord : c'est elle qui compte si le texte est coupé.
    private fun describe(thread: Thread, error: Throwable): String {
        val causes = generateSequence(error) { it.cause }.take(5).toList().asReversed()
        val trace = causes.joinToString("\ncause de : ") { cause ->
            "$cause\n" + cause.stackTrace.take(25).joinToString("\n") { "  $it" }
        }
        return "Fil ${thread.name}\n$trace".take(4000)
    }

    // Temps de jeu et mémoire au moment de l'écriture, puis ce que le jeu a raconté.
    private fun snapshot(context: Context): String {
        val runtime = Runtime.getRuntime()
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val phone = ActivityManager.MemoryInfo().also { manager.getMemoryInfo(it) }
        val seconds = (SystemClock.elapsedRealtime() - started) / 1000
        return "Jeu ouvert depuis ${seconds / 60} min ${seconds % 60} s\n" +
            "Mémoire Java ${(runtime.totalMemory() - runtime.freeMemory()) shr 20}/${runtime.maxMemory() shr 20} Mo, " +
            "native ${Debug.getNativeHeapAllocatedSize() shr 20} Mo, " +
            "téléphone ${phone.availMem shr 20} Mo libres sur ${phone.totalMem shr 20}" +
            (if (phone.lowMemory) " (mémoire basse)" else "") + "\n" + warnings + journal
    }

    // Aussi gardé par Android avec la raison de l'arrêt, même sans journal.
    fun note(context: Context, short: String) {
        if (Build.VERSION.SDK_INT < 30) return
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val bytes = short.toByteArray()
        manager.setProcessStateSummary(bytes.copyOf(minOf(bytes.size, 128)))
    }

    // Écrit à part, pour ne jamais faire attendre le jeu.
    fun keep(context: Context, text: String) {
        journal = text
        writer.execute {
            runCatching {
                File(context.filesDir, "journal-${Process.myPid()}-.txt").writeText(snapshot(context))
                prune(context, "journal-")
            }
        }
    }

    fun memoryWarning(level: Int) {
        val seconds = (SystemClock.elapsedRealtime() - started) / 1000
        warnings = "Alerte mémoire d'Android (niveau $level) après $seconds s\n" + warnings.take(300)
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
                    "doing" to (info.processStateSummary?.let { String(it) } ?: "inconnu (ancienne version)"),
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

    // Le fichier de ce lancement-là : même numéro de processus, écrit avant son arrêt.
    private fun ofRun(context: Context, prefix: String, info: ApplicationExitInfo) =
        files(context, "$prefix-${info.pid}-").firstOrNull { it.lastModified() <= info.timestamp + 30_000 }?.readText()

    private fun details(context: Context, info: ApplicationExitInfo): String {
        val where = if (info.importance <= RunningAppProcessInfo.IMPORTANCE_VISIBLE) "à l'écran" else "en arrière-plan"
        val head = "Le jeu était $where\n${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}\n" +
            "Mémoire du jeu : ${info.pss / 1024} Mo (${info.rss / 1024} Mo en tout)\n${info.description ?: ""}\n"
        val error = if (info.reason == ApplicationExitInfo.REASON_CRASH) ofRun(context, "plantage", info) else null
        val journal = ofRun(context, "journal", info)
        return head +
            "== Erreur ==\n" + (error ?: trace(info) ?: "Android n'a pas gardé le détail.") + "\n" +
            "== Ce qu'il faisait ==\n" + (journal ?: "Pas de journal (ancienne version).")
    }

    private fun trace(info: ApplicationExitInfo): String? {
        val trace = runCatching { info.traceInputStream?.use { String(it.readBytes(), Charsets.ISO_8859_1) } }.getOrNull()
            ?: return null
        // Un blocage : la pile du fil principal. Une erreur native : un format binaire, dont on garde les mots.
        if (info.reason == ApplicationExitInfo.REASON_ANR) {
            return trace.substring(maxOf(0, trace.indexOf("\"main\""))).take(4000)
        }
        return Regex("[ -~]{4,}").findAll(trace).map { it.value }.distinct().joinToString("\n").take(4000)
    }
}
