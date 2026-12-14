package com.pulsebt.android

import android.os.Build
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext

private val PulseDarkMinimalScheme = darkColorScheme(
    primary = Color(0xFF4F86FF),
    secondary = Color(0xFF8C52FF),
    background = Color(0xFF0B0D12),
    surface = Color(0xFF141822),
    surfaceVariant = Color(0xFF1E2433),
    onPrimary = Color.White,
    onBackground = Color(0xFFF3F5F9),
    onSurface = Color(0xFFF3F5F9)
)

@Composable
fun PulseTheme(
    useMaterialYou: Boolean,
    content: @Composable () -> Unit
) {
    val context = LocalContext.current
    val colorScheme = if (useMaterialYou && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        dynamicDarkColorScheme(context)
    } else {
        PulseDarkMinimalScheme
    }

    MaterialTheme(
        colorScheme = colorScheme,
        content = content
    )
}
