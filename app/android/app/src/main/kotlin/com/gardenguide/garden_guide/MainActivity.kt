package com.gardenguide.garden_guide

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // The splash hand-over (see lib/app/splash.dart): Android shows its own
        // splash screen first, then the app's splash takes over. The two look the
        // same, and these lines keep the switch invisible.

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            // Lay the app out behind the status bar and the navigation bar, like
            // Android's splash screen. Then the middle of the app is the middle of
            // the screen, so the leaf doesn't jump. (Android 15 and newer always
            // do this.)
            window.setDecorFitsSystemWindows(false)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12 and newer normally fade their splash screen's leaf out
            // before showing the app, so the leaf would blink. The app's first
            // frame looks the same, so take Android's splash screen away at once.
            splashScreen.setOnExitAnimationListener { splashScreenView ->
                splashScreenView.remove()
            }
        }
    }
}
