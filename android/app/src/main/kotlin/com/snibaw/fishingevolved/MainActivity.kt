package com.snibaw.fishingevolved

import android.os.Bundle
import com.google.android.gms.games.PlayGamesSdk
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Google Play Jeux (classements, sauvegarde dans le cloud) : à initialiser avant la connexion.
        PlayGamesSdk.initialize(this)
        super.onCreate(savedInstanceState)
    }
}
