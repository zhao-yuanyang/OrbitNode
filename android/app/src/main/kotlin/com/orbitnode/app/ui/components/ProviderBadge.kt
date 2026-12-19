package com.orbitnode.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.Dns
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Memory
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.ui.theme.OrbitStyle

fun CloudProvider.vectorIcon(): ImageVector = when (this) {
    CloudProvider.GCP -> Icons.Rounded.Cloud
    CloudProvider.AZURE -> Icons.Rounded.GridView
    CloudProvider.DIGITAL_OCEAN -> Icons.Rounded.WaterDrop
    CloudProvider.AWS -> Icons.Rounded.Dns
    CloudProvider.VULTR -> Icons.Rounded.Bolt
    CloudProvider.ALIYUN -> Icons.Rounded.Public
    CloudProvider.OTHER -> Icons.Rounded.Memory
}

@Composable
fun ProviderIcon(
    provider: CloudProvider,
    size: Dp = 42.dp,
    modifier: Modifier = Modifier
) {
    val corner = size * 0.32f
    Box(
        modifier = modifier
            .size(size)
            .clip(RoundedCornerShape(corner))
            .background(provider.tintColor.copy(alpha = 0.14f)),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = provider.vectorIcon(),
            contentDescription = provider.displayName,
            tint = provider.tintColor,
            modifier = Modifier.size(size * 0.48f)
        )
    }
}

@Composable
fun ProviderBadge(
    provider: CloudProvider,
    compact: Boolean = false,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(7.dp))
            .background(provider.tintColor.copy(alpha = 0.14f))
            .padding(horizontal = if (compact) 6.dp else 9.dp, vertical = 3.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (compact) 4.dp else 6.dp)
    ) {
        Icon(
            imageVector = provider.vectorIcon(),
            contentDescription = null,
            tint = provider.tintColor,
            modifier = Modifier.size(if (compact) 11.dp else 13.dp)
        )
        Text(
            text = if (compact) provider.shortCode else provider.displayName,
            color = provider.tintColor,
            fontSize = if (compact) 10.sp else 12.sp,
            fontWeight = FontWeight.Bold
        )
    }
}

@Composable
fun ProviderPicker(
    selected: CloudProvider,
    onSelect: (CloudProvider) -> Unit,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        for (provider in CloudProvider.integratedProviders) {
            val isSelected = provider == selected
            Row(
                modifier = Modifier
                    .heightIn(min = 42.dp)
                    .clip(CircleShape)
                    .background(if (isSelected) OrbitStyle.accent else Color.White.copy(alpha = 0.08f))
                    .clickable { onSelect(provider) }
                    .padding(horizontal = 14.dp, vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Icon(
                    imageVector = provider.vectorIcon(),
                    contentDescription = null,
                    tint = if (isSelected) OrbitStyle.ink else provider.tintColor,
                    modifier = Modifier.size(16.dp)
                )
                Text(
                    text = provider.displayName,
                    color = if (isSelected) OrbitStyle.ink else Color.White,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold
                )
            }
        }
    }
}
