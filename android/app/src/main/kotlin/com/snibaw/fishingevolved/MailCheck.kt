package com.snibaw.fishingevolved

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

// Filet de secours des notifications de messages : Android réveille ce travail environ toutes les heures, et dès
// le retour du réseau s'il était dû. Il demande au serveur les messages arrivés depuis que le jeu a quitté l'écran, et
// annonce ceux que Firebase n'a pas livrés.
object MailCheck {
    private const val JOB = 41
    // Chaque passage compte dans les 100 000 requêtes par jour du serveur, jeu fermé compris.
    private const val EVERY = 60 * 60 * 1000L

    private fun prefs(context: Context) = context.getSharedPreferences("mail", Context.MODE_PRIVATE)

    private fun scheduler(context: Context) = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler

    // Appelé par le jeu (lib/state/push.dart) avec la session du joueur et ses réglages.
    fun watch(context: Context, url: String, session: String, team: Boolean, dm: Boolean, lang: String) {
        if (session.isEmpty() || (!team && !dm)) return stop(context)
        prefs(context).edit()
            .putString("url", url).putString("session", session)
            .putBoolean("team", team).putBoolean("dm", dm).putString("lang", lang)
            .apply()
        if (prefs(context).getLong("seen", 0) == 0L) onScreen(context)
        // Le reprogrammer à chaque lancement repousserait sans fin le prochain passage.
        if (scheduler(context).getPendingJob(JOB)?.intervalMillis == EVERY) return
        scheduler(context).schedule(
            JobInfo.Builder(JOB, ComponentName(context, MailJob::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPeriodic(EVERY)
                .setPersisted(true)
                .build(),
        )
    }

    private fun stop(context: Context) {
        scheduler(context).cancel(JOB)
        prefs(context).edit().remove("session").apply()
    }

    // Le jeu arrive à l'écran ou le quitte : tout ce qui précède a pu y être vu.
    fun onScreen(context: Context) = prefs(context).edit().putLong("seen", System.currentTimeMillis()).apply()

    // Vrai une seule fois par message d'une discussion ([at] : son heure sur le serveur).
    fun fresh(context: Context, tag: String, at: Long): Boolean {
        if (at <= prefs(context).getLong("at:$tag", 0)) return false
        prefs(context).edit().putLong("at:$tag", at).apply()
        return true
    }

    // Hors de l'écran principal : attend le réseau.
    fun check(context: Context) {
        if (Push.visible) return
        val saved = prefs(context)
        val session = saved.getString("session", null) ?: return
        val seen = saved.getLong("seen", 0)
        val ask = JSONObject()
            .put("ago", maxOf(0L, System.currentTimeMillis() - seen))
            .put("team", saved.getBoolean("team", true))
            .put("dm", saved.getBoolean("dm", true))
            .put("lang", saved.getString("lang", "fr"))
        val link = URL(URL(saved.getString("url", null) ?: return), "api/push/missed").openConnection() as HttpURLConnection
        try {
            link.requestMethod = "POST"
            link.connectTimeout = 15_000
            link.readTimeout = 15_000
            link.doOutput = true
            link.setRequestProperty("authorization", "Bearer $session")
            link.setRequestProperty("content-type", "application/json")
            link.outputStream.use { it.write(ask.toString().toByteArray()) }
            // Déconnecté depuis : plus rien à surveiller.
            if (link.responseCode == 401) return stop(context)
            if (link.responseCode != 200) return
            val messages = JSONObject(link.inputStream.bufferedReader().use { it.readText() }).getJSONArray("messages")
            // Le jeu a été ouvert pendant la demande : elle ne vaut plus.
            if (saved.getLong("seen", 0) != seen) return
            for (i in 0 until messages.length()) {
                val m = messages.getJSONObject(i)
                Push.show(context, m.keys().asSequence().associateWith { m.getString(it) })
            }
        } finally {
            link.disconnect()
        }
    }
}

class MailJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        thread {
            // Sans réseau ou serveur muet : ce sera au prochain passage.
            runCatching { MailCheck.check(applicationContext) }
            jobFinished(params, false)
        }
        return true
    }

    override fun onStopJob(params: JobParameters) = false
}
