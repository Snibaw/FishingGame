package com.snibaw.fishingevolved

import android.annotation.TargetApi
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Person
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.drawable.Icon
import android.os.Build
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import java.io.File
import java.util.Locale

// Notifications envoyées par le serveur (server/src/push.js). Elles ne sont actives qu'avec les identifiants Firebase
// dans res/values/push.xml : sans ce fichier, Firebase ne démarre pas et rien n'est demandé.
object Push {
    // Le jeu est à l'écran : la bulle et les invitations s'y voient déjà, pas de notification.
    @Volatile
    var visible = false

    private const val PREFIX = "push:"
    private const val FLAG = "fanion.png"

    fun token(context: Context, done: (String?) -> Unit) {
        if (FirebaseApp.getApps(context).isEmpty()) return done(null)
        FirebaseMessaging.getInstance().token.addOnCompleteListener { done(if (it.isSuccessful) it.result else null) }
    }

    // Le jeu revient à l'écran : ce qui attendait n'a plus lieu d'être.
    fun clear(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.activeNotifications.forEach { if (it.tag?.startsWith(PREFIX) == true) manager.cancel(it.tag, it.id) }
    }

    // Le fanion de l'équipage, dessiné par le jeu (lib/state/push.dart) et gardé pour les messages reçus jeu fermé.
    fun keepFlag(context: Context, png: ByteArray) = File(context.filesDir, FLAG).writeBytes(png)

    private fun drawable(context: Context, id: Int): Bitmap = BitmapFactory.decodeResource(context.resources, id)

    private fun captain(context: Context): Bitmap = round(drawable(context, R.drawable.ic_capitaine))

    private fun intent(context: Context) = Intent(context, MainActivity::class.java)
        .setAction(Intent.ACTION_VIEW)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)

    // Le portrait d'un marin (tool/notif_art.py). Un skin plus récent que ce jeu : le marin classique.
    private fun portrait(context: Context, face: String): Bitmap {
        @Suppress("DiscouragedApi")
        val id = context.resources.getIdentifier("visage_${face.lowercase(Locale.ROOT)}", "drawable", context.packageName)
        return drawable(context, if (id != 0) id else R.drawable.visage_classique)
    }

    // Découpé en rond : Android ne le fait pas partout.
    private fun round(source: Bitmap): Bitmap {
        val out = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP) }
        Canvas(out).drawCircle(source.width / 2f, source.height / 2f, source.width / 2f, paint)
        return out
    }

    // La porte de la coop, avec celui qui invite à gauche.
    private fun invitation(context: Context, host: Bitmap): Bitmap {
        val raw = BitmapFactory.Options().apply { inScaled = false }
        val scene = BitmapFactory.decodeResource(context.resources, R.drawable.notif_porte, raw).copy(Bitmap.Config.ARGB_8888, true)
        val canvas = Canvas(scene)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { isFilterBitmap = true }
        // Les mesures sont celles de l'image, 644 × 322.
        val k = scene.width / 644f
        val face = RectF(28 * k, 128 * k, 160 * k, 260 * k)
        canvas.drawBitmap(host, null, face, paint)
        canvas.drawOval(face, paint.apply { style = Paint.Style.STROKE; strokeWidth = 6 * k; color = Color.WHITE })
        return scene
    }

    // Le boss sur fond d'eau profonde, avec le dessin que le jeu embarque. Null s'il n'y est pas.
    private fun bossScene(context: Context, boss: String): Bitmap? {
        if (!boss.matches(Regex("\\w+"))) return null
        val fish = runCatching {
            context.assets.open("flutter_assets/assets/sprites/fish/$boss.webp").use { BitmapFactory.decodeStream(it) }
        }.getOrNull() ?: return null
        val out = Bitmap.createBitmap(644, 322, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val water = Paint().apply {
            shader = LinearGradient(0f, 0f, 0f, 322f, 0xFF0D5C77.toInt(), 0xFF04243A.toInt(), Shader.TileMode.CLAMP)
        }
        canvas.drawRect(0f, 0f, 644f, 322f, water)
        val k = minOf(580f / fish.width, 280f / fish.height)
        val w = fish.width * k
        val h = fish.height * k
        canvas.drawBitmap(fish, null, RectF((644 - w) / 2, (322 - h) / 2, (644 + w) / 2, (322 + h) / 2), Paint(Paint.FILTER_BITMAP_FLAG))
        return out
    }

    // Appelé par Firebase et par le rattrapage (MailCheck.kt), parfois en même temps.
    @Synchronized
    fun show(context: Context, data: Map<String, String>) {
        if (visible) return
        val kind = data["k"] ?: return
        // « from » : le rattrapage d'un serveur pas encore à jour.
        val from = data["who"] ?: data["from"] ?: ""
        val title = data["title"] ?: ""
        val body = data["body"] ?: ""
        val french = Locale.getDefault().language == "fr"
        val channel = when (kind) {
            "team" -> "equipage" to if (french) "Messages d'équipage" else "Crew messages"
            "dm" -> "prives" to if (french) "Messages privés" else "Private messages"
            "invite" -> "coop" to if (french) "Invitations en coop" else "Co-op invites"
            "help", "helper" -> "aide" to if (french) "Appels à l'aide" else "Calls for help"
            "admin" -> "snibaw" to if (french) "Messages de Snibaw" else "Messages from Snibaw"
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
        // Un message déjà annoncé (par l'autre chemin) ne sonne pas une deuxième fois.
        val at = data["at"]?.toLongOrNull()
        if (at != null && (kind == "team" || kind == "dm") && !MailCheck.fresh(context, tag, at)) return
        val open = intent(context)
            .putExtra("push", kind)
            .putExtra("from", from)
        val tap = PendingIntent.getActivity(context, tag.hashCode(), open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val face = if (kind == "admin") captain(context) else round(portrait(context, data["face"] ?: ""))
        builder
            .setSmallIcon(R.drawable.ic_notif)
            .setColor(0xFF02B4A8.toInt())
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(tap)
            .setAutoCancel(true)
        val boss = if (kind == "help") bossScene(context, data["boss"] ?: "") else null
        if (boss != null) {
            // Le boss qui résiste, dépliée.
            builder
                .setLargeIcon(face)
                .setStyle(Notification.BigPictureStyle().bigPicture(boss).bigLargeIcon(null as Bitmap?))
        } else if (kind == "help" || kind == "helper") {
            builder.setLargeIcon(face).setStyle(Notification.BigTextStyle().bigText(body))
        } else if (kind == "invite") {
            // Une image propre à l'invitation, dépliée. Android n'a pas les deux : elle n'est donc pas une conversation.
            builder
                .setLargeIcon(face)
                .setStyle(Notification.BigPictureStyle().bigPicture(invitation(context, face)).bigLargeIcon(null as Bitmap?))
        } else {
            val team = kind == "team"
            val flag = if (team) BitmapFactory.decodeFile(File(context.filesDir, FLAG).path) else null
            val picture = flag?.let(::round) ?: face
            builder.setLargeIcon(picture).setCategory(Notification.CATEGORY_MESSAGE)
            if (Build.VERSION.SDK_INT >= 28) {
                conversation(context, builder, tag, open, picture, face, from, data["text"]?.ifEmpty { null } ?: body, if (team) title else null)
            } else {
                builder.setStyle(Notification.BigTextStyle().bigText(body))
            }
        }
        // Autorisation refusée : Android ignore simplement la notification.
        manager.notify(tag, 1, builder.build())
    }

    // Déclarée comme une conversation, la notification montre le visage ou le fanion en grand, avec l'icône du jeu
    // dans le coin (Android 11 et plus). [crew] : le nom de l'équipage, titre de sa conversation.
    @TargetApi(28)
    private fun conversation(
        context: Context, builder: Notification.Builder, tag: String, open: Intent,
        picture: Bitmap, face: Bitmap, from: String, text: String, crew: String?,
    ) {
        val sender = Person.Builder().setName(from).setKey(from).setIcon(Icon.createWithBitmap(face)).build()
        val me = Person.Builder().setName(if (Locale.getDefault().language == "fr") "Toi" else "You").build()
        val style = Notification.MessagingStyle(me).addMessage(Notification.MessagingStyle.Message(text, System.currentTimeMillis(), sender))
        if (crew != null) style.setConversationTitle(crew).setGroupConversation(true)
        builder.setStyle(style)
        if (Build.VERSION.SDK_INT < 30) return
        val shortcut = ShortcutInfo.Builder(context, tag)
            .setLongLived(true)
            .setShortLabel(crew ?: from)
            .setIcon(Icon.createWithBitmap(picture))
            .setPerson(sender)
            .setIntent(open)
            .build()
        runCatching { context.getSystemService(ShortcutManager::class.java).pushDynamicShortcut(shortcut) }
        builder.setShortcutId(tag)
    }
}

class PushService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) = Push.show(this, message.data)
}
