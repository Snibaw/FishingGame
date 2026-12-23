package com.snibaw.fishingevolved

import android.app.Application
import android.content.ComponentCallbacks2
import android.content.Context

// Présente avant tout le reste, y compris quand Android réveille le jeu en arrière-plan (notification, mise à
// jour) : une erreur à ce moment-là laisse aussi sa pile (CrashLog.kt).
class FishingApp : Application() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        CrashLog.install(base)
    }

    override fun onCreate() {
        super.onCreate()
        // La version qui tourne, pour les rapports.
        runCatching { CrashLog.note(this, "${packageManager.getPackageInfo(packageName, 0).versionName} lancement") }
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        // Le niveau 20 veut seulement dire que le jeu n'est plus à l'écran.
        if (level != ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) CrashLog.memoryWarning(level)
    }
}
