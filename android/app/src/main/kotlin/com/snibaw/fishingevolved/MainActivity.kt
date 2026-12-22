package com.snibaw.fishingevolved

import android.os.Bundle
import com.google.android.gms.games.PlayGamesSdk
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Google Play Jeux (classements, sauvegarde dans le cloud) : à initialiser avant la connexion.
        PlayGamesSdk.initialize(this)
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
