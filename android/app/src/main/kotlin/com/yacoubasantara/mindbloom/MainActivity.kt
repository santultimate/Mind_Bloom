package com.yacoubasantara.mindbloom

import android.os.Bundle
import androidx.activity.enableEdgeToEdge
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Android 15+ (targetSdk 35): opt into edge-to-edge with back-compat helpers.
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
    }
}
