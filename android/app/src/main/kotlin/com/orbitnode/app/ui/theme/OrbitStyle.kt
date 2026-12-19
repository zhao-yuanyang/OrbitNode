package com.orbitnode.app.ui.theme

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.cos
import kotlin.math.sin

object OrbitStyle {
    val ink = Color(0xFF070C15)        // (0.026, 0.047, 0.082)
    val panel = Color(0xFF141C27)      // (0.077, 0.108, 0.153)
    val panelElevated = Color(0xFF1A2433)
    val muted = Color(0xFFADBDCF)      // (0.68, 0.74, 0.81)
    val line = Color.White.copy(alpha = 0.10f)
    val accent = Color(0xFF4DE7C2)     // (0.302, 0.906, 0.761) Mint
    val warning = Color(0xFFFFC25C)    // (1.0, 0.76, 0.36)
    val critical = Color(0xFFFF707A)   // (1.0, 0.44, 0.48)
    val beaconBlue = Color(0xFF3DADFF) // (0.24, 0.68, 1.00)
}

private val OrbitDarkColors = darkColorScheme(
    primary = OrbitStyle.accent,
    onPrimary = OrbitStyle.ink,
    secondary = OrbitStyle.beaconBlue,
    onSecondary = OrbitStyle.ink,
    background = OrbitStyle.ink,
    onBackground = Color.White,
    surface = OrbitStyle.panel,
    onSurface = Color.White,
    surfaceVariant = OrbitStyle.panelElevated,
    onSurfaceVariant = OrbitStyle.muted,
    error = OrbitStyle.critical,
    onError = OrbitStyle.ink,
    outline = OrbitStyle.line
)

@Composable
fun OrbitNodeTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = OrbitDarkColors,
        content = content
    )
}

/**
 * Vector OrbitNode geometric logo matching iOS `OrbitMark` & `LaunchMark.svg`.
 */
@Composable
fun OrbitMark(
    size: Dp = 38.dp,
    rotationDegrees: Float = 0f,
    isLoading: Boolean = false,
    reduceMotion: Boolean = false,
    modifier: Modifier = Modifier
) {
    Canvas(modifier = modifier.size(size)) {
        val s = this.size.minDimension
        val center = Offset(this.size.width / 2f, this.size.height / 2f)

        // Letter N path in local coordinates
        val letterPath = Path().apply {
            moveTo(s * 0.20f, s * 0.834f)
            quadraticTo(s * 0.28f, s * 0.83f, s * 0.28f, s * 0.72f)
            lineTo(s * 0.28f, s * 0.26f)
            lineTo(s * 0.72f, s * 0.74f)
            lineTo(s * 0.72f, s * 0.26f)
        }
        drawPath(
            path = letterPath,
            color = Color.White,
            style = Stroke(
                width = s * 0.089f,
                cap = StrokeCap.Round,
                join = StrokeJoin.Round
            )
        )

        rotate(degrees = rotationDegrees, pivot = center) {
            val pad = s * 0.05f
            val arcDiameter = s - pad * 2f
            val baseColor = if (isLoading && reduceMotion) OrbitStyle.accent else Color.White
            val sweepBrush = Brush.sweepGradient(
                0.00f to baseColor,
                0.72f to baseColor,
                0.93f to (if (isLoading) OrbitStyle.accent else Color.White),
                1.00f to baseColor,
                center = center
            )

            // 0.93 full turn (= 334.8 degrees) starting at -32 degrees
            drawArc(
                brush = sweepBrush,
                startAngle = -32f,
                sweepAngle = 334.8f,
                useCenter = false,
                topLeft = Offset(pad, pad),
                size = Size(arcDiameter, arcDiameter),
                style = Stroke(width = s * 0.079f, cap = StrokeCap.Round)
            )

            // Mint dot sitting in the opening of the orbit
            val dotCenter = Offset(center.x + s * 0.32f, center.y - s * 0.316f)
            val dotRadius = s * 0.0595f
            if (isLoading) {
                drawCircle(
                    brush = Brush.radialGradient(
                        colors = listOf(OrbitStyle.accent.copy(alpha = 0.75f), Color.Transparent),
                        center = dotCenter,
                        radius = dotRadius * 3.2f
                    ),
                    radius = dotRadius * 3.2f,
                    center = dotCenter
                )
            }
            drawCircle(
                color = OrbitStyle.accent,
                radius = dotRadius,
                center = dotCenter
            )
        }
    }
}

@Composable
fun OrbitIconButton(
    icon: ImageVector,
    contentDescriptionText: String,
    highlighted: Boolean = false,
    size: Dp = 44.dp,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .size(size)
            .clip(CircleShape)
            .background(if (highlighted) OrbitStyle.accent else OrbitStyle.panel.copy(alpha = 0.82f))
            .border(1.dp, OrbitStyle.line, CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = contentDescriptionText },
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = if (highlighted) OrbitStyle.ink else Color.White,
            modifier = Modifier.size(20.dp)
        )
    }
}

@Composable
fun OrbitActionButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    primary: Boolean = true,
    compact: Boolean = false,
    enabled: Boolean = true,
    content: @Composable RowScope.() -> Unit
) {
    val shape = RoundedCornerShape(if (compact) 22.dp else 15.dp)
    Button(
        onClick = onClick,
        enabled = enabled,
        shape = shape,
        colors = ButtonDefaults.buttonColors(
            containerColor = if (primary) OrbitStyle.accent else OrbitStyle.accent.copy(alpha = 0.14f),
            contentColor = if (primary) OrbitStyle.ink else OrbitStyle.accent,
            disabledContainerColor = if (primary) OrbitStyle.accent.copy(alpha = 0.42f) else OrbitStyle.accent.copy(alpha = 0.08f),
            disabledContentColor = if (primary) OrbitStyle.ink.copy(alpha = 0.55f) else OrbitStyle.accent.copy(alpha = 0.45f)
        ),
        contentPadding = PaddingValues(horizontal = if (compact) 14.dp else 16.dp, vertical = 10.dp),
        modifier = modifier
            .then(if (compact) Modifier else Modifier.fillMaxWidth())
            .heightIn(min = 44.dp)
    ) {
        content()
    }
}

@Composable
fun OrbitHeading(
    title: String,
    icon: ImageVector,
    modifier: Modifier = Modifier
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = OrbitStyle.accent,
            modifier = Modifier.size(17.dp)
        )
        Text(
            text = title,
            color = Color.White,
            fontSize = 16.sp,
            fontWeight = FontWeight.SemiBold
        )
    }
}

@Composable
fun OrbitPanel(
    modifier: Modifier = Modifier,
    padding: Dp = 16.dp,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(21.dp))
            .background(OrbitStyle.panel)
            .border(1.dp, OrbitStyle.line, RoundedCornerShape(21.dp))
            .padding(padding),
        content = content
    )
}

@Composable
fun <T> OrbitSegmentedControl(
    options: List<Pair<T, String>>,
    selected: T,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    activeColor: Color = OrbitStyle.accent
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Color.White.copy(alpha = 0.07f))
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        for ((value, label) in options) {
            val isSelected = value == selected
            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(38.dp)
                    .clip(RoundedCornerShape(11.dp))
                    .background(if (isSelected) activeColor else Color.Transparent)
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        onClick = { onSelect(value) }
                    ),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = label,
                    color = if (isSelected) OrbitStyle.ink else Color.White.copy(alpha = 0.85f),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 6.dp)
                )
            }
        }
    }
}

@Composable
fun OrbitTextField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    label: String? = null,
    monospace: Boolean = false,
    singleLine: Boolean = true,
    minLines: Int = 1,
    visualTransformation: androidx.compose.ui.text.input.VisualTransformation =
        androidx.compose.ui.text.input.VisualTransformation.None,
    keyboardOptions: androidx.compose.foundation.text.KeyboardOptions =
        androidx.compose.foundation.text.KeyboardOptions.Default
) {
    Column(modifier = modifier.fillMaxWidth()) {
        if (!label.isNullOrEmpty()) {
            Text(
                text = label,
                color = OrbitStyle.muted,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier.padding(bottom = 5.dp)
            )
        }
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            placeholder = {
                Text(
                    text = placeholder,
                    color = Color.White.copy(alpha = 0.34f),
                    fontSize = 14.sp,
                    fontFamily = if (monospace) FontFamily.Monospace else FontFamily.Default
                )
            },
            textStyle = TextStyle(
                color = Color.White,
                fontSize = 14.sp,
                fontFamily = if (monospace) FontFamily.Monospace else FontFamily.Default
            ),
            singleLine = singleLine,
            minLines = minLines,
            visualTransformation = visualTransformation,
            keyboardOptions = keyboardOptions,
            shape = RoundedCornerShape(13.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedBorderColor = OrbitStyle.accent.copy(alpha = 0.75f),
                unfocusedBorderColor = OrbitStyle.line,
                focusedContainerColor = OrbitStyle.ink.copy(alpha = 0.55f),
                unfocusedContainerColor = OrbitStyle.ink.copy(alpha = 0.40f),
                cursorColor = OrbitStyle.accent
            ),
            modifier = Modifier.fillMaxWidth()
        )
    }
}
