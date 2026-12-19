package com.orbitnode.app.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.CloudDone
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Error
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material.icons.rounded.Sensors
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.ui.theme.OrbitStyle
import com.orbitnode.app.viewmodels.ToastIcon
import com.orbitnode.app.viewmodels.ToastItem

private fun ToastIcon.toImageVector(): ImageVector = when (this) {
    ToastIcon.CHECK -> Icons.Rounded.CheckCircle
    ToastIcon.WARNING -> Icons.Rounded.Warning
    ToastIcon.ERROR -> Icons.Rounded.Error
    ToastIcon.INFO -> Icons.Rounded.Info
    ToastIcon.COPY -> Icons.Rounded.ContentCopy
    ToastIcon.CLIPBOARD -> Icons.Rounded.ContentPaste
    ToastIcon.SPARKLES -> Icons.Rounded.AutoAwesome
    ToastIcon.GLOBE -> Icons.Rounded.Public
    ToastIcon.TRASH -> Icons.Rounded.Delete
    ToastIcon.LOCATION -> Icons.Rounded.MyLocation
    ToastIcon.RADAR -> Icons.Rounded.Sensors
    ToastIcon.DOWNLOAD -> Icons.Rounded.Download
    ToastIcon.CLOUD -> Icons.Rounded.CloudDone
}

@Composable
fun ToastBannerHost(
    item: ToastItem?,
    modifier: Modifier = Modifier
) {
    AnimatedVisibility(
        visible = item != null,
        enter = slideInVertically(initialOffsetY = { -it }) + fadeIn(),
        exit = slideOutVertically(targetOffsetY = { -it }) + fadeOut(),
        modifier = modifier
    ) {
        if (item != null) {
            ToastBanner(item)
        }
    }
}

@Composable
fun ToastBanner(
    item: ToastItem,
    modifier: Modifier = Modifier
) {
    val shape = RoundedCornerShape(19.dp)
    Row(
        modifier = modifier
            .shadow(14.dp, shape)
            .clip(shape)
            .background(OrbitStyle.panel.copy(alpha = 0.94f))
            .border(1.dp, OrbitStyle.line, shape)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Icon(
            imageVector = item.icon.toImageVector(),
            contentDescription = null,
            tint = item.tint,
            modifier = Modifier.size(18.dp)
        )
        Text(
            text = item.message,
            color = Color.White,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis
        )
    }
}
