package com.pulsebt.android

import android.os.Build
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext

object TelegramColors {
    val Accent             = Color(0xFF4F86FF)
    val AccentLight        = Color(0xFF7BA4FF)
    val BubbleOutgoing     = Color(0xFF4F86FF)
    val BubbleIncomingDark = Color(0xFF1E2433)
    val CanvasDark         = Color(0xFF0B0D12)
    val Surface1Dark       = Color(0xFF141822)
    val Surface2Dark       = Color(0xFF1E2433)
    val DividerDark        = Color(0xFF262D40)
    val TextPrimaryDark    = Color(0xFFF3F5F9)
    val TextSecondaryDark  = Color(0xFF8D96A8)
    val OnlineGreen        = Color(0xFF52E08A)
    val Destructive        = Color(0xFFFF6B6B)
}

object TgSenderColors {
    private val palette = listOf(
        Color(0xFFFC5C51), Color(0xFFFA790F), Color(0xFF895DD5), Color(0xFF0FB297),
        Color(0xFF00C1A6), Color(0xFF3CA5EC), Color(0xFFFF5274)
    )
    fun forSender(seed: String): Color {
        val hash = seed.fold(0) { acc, c -> acc + c.code }
        return palette[(hash % palette.size + palette.size) % palette.size]
    }
}

private val TelegramDarkScheme = darkColorScheme(
    primary = TelegramColors.Accent,
    secondary = TelegramColors.BubbleOutgoing,
    background = TelegramColors.CanvasDark,
    surface = TelegramColors.Surface1Dark,
    surfaceVariant = TelegramColors.Surface2Dark,
    outline = TelegramColors.DividerDark,
    onPrimary = Color.White,
    onBackground = TelegramColors.TextPrimaryDark,
    onSurface = TelegramColors.TextPrimaryDark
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
        TelegramDarkScheme
    }

    MaterialTheme(
        colorScheme = colorScheme,
        content = content
    )
}
