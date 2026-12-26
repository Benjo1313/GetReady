package com.benkaul.getready.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color

@Immutable
class Palette(
    val background: Color,
    val backgroundAccent: Color,
    val surface: Color,
    val elevated: Color,
    val text: Color,
    val textSecondary: Color,
    val border: Color,
    /** Accent for text and icons, light enough to read on dark surfaces. */
    val accent: Color,
    val success: Color,
)

private val Light = Palette(
    background = Color(0xFFFFFAF0),
    backgroundAccent = Color(0xFFFFE0B8),
    surface = Color(0xFFFFFEFA),
    elevated = Color.White,
    text = Color(0xFF331F14),
    textSecondary = Color(0xFF6E5C52),
    border = Color(0xFFE8D9C7),
    accent = Color(0xFF7D29AD),
    success = Color(0xFF1B7A60),
)
private val Dark = Palette(
    background = Color(0xFF1A1312),
    backgroundAccent = Color(0xFF3B211A),
    surface = Color(0xFF261C1A),
    elevated = Color(0xFF332521),
    text = Color(0xFFFFF5E6),
    textSecondary = Color(0xFFC7B0A1),
    border = Color(0xFF574038),
    accent = Color(0xFFD9A0EE),
    success = Color(0xFF57C9A6),
)

object Brand {
    val ink = Color(0xFF331F14)
    val coral = Color(0xFFFF7857)
    val coralDeep = Color(0xFFF04F47)
    val apricot = Color(0xFFFFC96E)
    val orange = Color(0xFFFF962E)
    val cobalt = Color(0xFF405CE6)
    val cobaltDeep = Color(0xFF2E40B8)
    val berry = Color(0xFFA64AC9)
    val berryDeep = Color(0xFF7D29AD)
    val mint = Color(0xFF57C9A6)
    val mintDeep = Color(0xFF269E7D)
    val destructive = Color(0xFFD63338)
    val primary = Brush.linearGradient(listOf(berry, berryDeep))
    val sunrise = Brush.linearGradient(listOf(Color(0xFFFF946E), Color(0xFFFFC773), Color(0xFFFFE8B8)))
}

val LocalPalette = staticCompositionLocalOf { Light }
val palette: Palette @Composable get() = LocalPalette.current

@Composable
fun GetReadyTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val p = if (dark) Dark else Light
    val base = if (dark) darkColorScheme() else lightColorScheme()
    val scheme = base.copy(
        primary = p.accent,
        onPrimary = if (dark) Brand.ink else Color.White,
        primaryContainer = Brand.berry.copy(alpha = 0.25f),
        onPrimaryContainer = p.text,
        secondaryContainer = Brand.berry.copy(alpha = 0.2f),
        onSecondaryContainer = p.text,
        tertiaryContainer = Brand.berry.copy(alpha = 0.2f),
        onTertiaryContainer = p.text,
        background = p.background,
        onBackground = p.text,
        surface = p.surface,
        onSurface = p.text,
        surfaceVariant = p.background,
        onSurfaceVariant = p.textSecondary,
        surfaceContainerLow = p.elevated,
        surfaceContainer = p.elevated,
        surfaceContainerHigh = p.elevated,
        surfaceContainerHighest = p.background,
        outline = p.border,
        outlineVariant = p.border,
    )
    MaterialTheme(colorScheme = scheme) {
        CompositionLocalProvider(LocalPalette provides p, LocalContentColor provides p.text, content = content)
    }
}

/** Parses a transit agency's "RRGGBB" route colour. */
fun hexColor(hex: String?): Color? {
    val cleaned = hex?.trimStart('#') ?: return null
    if (cleaned.length != 6) return null
    return cleaned.toLongOrNull(16)?.let { Color(0xFF000000 or it) }
}
