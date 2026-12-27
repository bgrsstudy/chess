package com.chess.chess_app

import android.os.Build
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onResume() {
        super.onResume()
        requestGameRefreshRate()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) requestGameRefreshRate()
    }

    @Suppress("DEPRECATION")
    private fun requestGameRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val screen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display ?: return
        } else {
            windowManager.defaultDisplay
        }
        val current = screen.mode
        // Allow nominal 59.94 Hz and small rounding errors in reported rates.
        val target = screen.supportedModes
            .filter {
                it.physicalWidth == current.physicalWidth &&
                    it.physicalHeight == current.physicalHeight &&
                    it.refreshRate in 59.9f..120.01f
            }
            .maxByOrNull { it.refreshRate } ?: return

        val params = window.attributes
        if (params.preferredDisplayModeId != target.modeId) {
            params.preferredDisplayModeId = target.modeId
            window.attributes = params
        }
    }
}
