package com.snibaw.fishingevolved

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import java.util.Locale

// Notifications envoyées par le serveur (server/src/push.js). Elles ne sont actives qu'avec les identifiants Firebase
// dans res/values/push.xml : sans ce fichier, Firebase ne démarre pas et rien n'est demandé.
object Push {
    // Le jeu est à l'écran : la bulle et les invitations s'y voient déjà, pas de notification.
    @Volatile
    var visible = false

    private const val PREFIX = "push:"

    fun token(context: Context, done: (String?) -> Unit) {
        if (FirebaseApp.getApps(context).isEmpty()) return done(null)
        FirebaseMessaging.getInstance().token.addOnCompleteListener { done(if (it.isSuccessful) it.result else null) }
    }

    // Le jeu revient à l'écran : ce qui attendait n'a plus lieu d'être.
    fun clear(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.activeNotifications.forEach { if (it.tag?.startsWith(PREFIX) == true) manager.cancel(it.tag, it.id) }
    }

    fun show(context: Context, data: Map<String, String>) {
        if (visible) return
        val kind = data["k"] ?: return
        val from = data["from"] ?: ""
        val french = Locale.getDefault().language == "fr"
        val channel = when (kind) {
            "team" -> "equipage" to if (french) "Messages d'équipage" else "Crew messages"
            "dm" -> "prives" to if (french) "Messages privés" else "Private messages"
            "invite" -> "coop" to if (french) "Invitations en coop" else "Co-op invites"
            else -> return
        }
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channel.first, channel.second, NotificationManager.IMPORTANCE_HIGH))
            Notification.Builder(context, channel.first)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
        }
        // Une notification par discussion, la dernière remplace la précédente.
        val tag = if (kind == "team") "$PREFIX$kind" else "$PREFIX$kind:$from"
        val open = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra("push", kind)
            .putExtra("from", from)
        val tap = PendingIntent.getActivity(context, tag.hashCode(), open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        builder
            .setSmallIcon(R.drawable.ic_notif)
            .setLargeIcon(BitmapFactory.decodeResource(context.resources, R.drawable.ic_jeu))
            .setColor(0xFF0E5C8C.toInt())
            .setContentTitle(data["title"])
            .setContentText(data["body"])
            .setStyle(Notification.BigTextStyle().bigText(data["body"]))
            .setContentIntent(tap)
            .setAutoCancel(true)
        // Autorisation refusée : Android ignore simplement la notification.
        manager.notify(tag, 1, builder.build())
    }
}

class PushService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) = Push.show(this, message.data)
}
