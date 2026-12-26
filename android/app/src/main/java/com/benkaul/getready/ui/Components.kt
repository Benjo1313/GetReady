package com.benkaul.getready.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.benkaul.getready.logic.TaskDefinition
import kotlin.math.ceil

val Small = RoundedCornerShape(12.dp)
val Medium = RoundedCornerShape(18.dp)
val Large = RoundedCornerShape(26.dp)

@Composable
fun ScreenBackground(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val p = palette
    Box(modifier.fillMaxSize().background(p.background)) {
        Canvas(Modifier.matchParentSize()) {
            drawCircle(p.backgroundAccent.copy(alpha = 0.55f), size.width * 0.45f, Offset(size.width * 0.96f, size.height * 0.98f))
            drawCircle(Brand.coral.copy(alpha = 0.08f), size.width * 0.31f, Offset(size.width * 0.06f, size.height * 0.05f))
        }
        content()
    }
}

/** Title bar, scrolling body and an optional pinned bottom button. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun PageScaffold(
    title: String,
    onBack: () -> Unit,
    actions: @Composable RowScope.() -> Unit = {},
    bottom: (@Composable () -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    ScreenBackground {
        Column(Modifier.fillMaxSize().safeDrawingPadding()) {
            Row(Modifier.fillMaxWidth().height(56.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") }
                Text(
                    title, Modifier.weight(1f).semantics { heading() }, fontSize = 19.sp, fontWeight = FontWeight.SemiBold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                actions()
            }
            Column(
                Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 32.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
                content = content,
            )
            // The keyboard needs the room more than the button does.
            if (bottom != null && !WindowInsets.isImeVisible) Box(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) { bottom() }
        }
    }
}

@Composable
fun Card(modifier: Modifier = Modifier, padding: Dp = 16.dp, content: @Composable ColumnScope.() -> Unit) {
    Surface(
        modifier.fillMaxWidth(), shape = Medium, color = palette.elevated, contentColor = palette.text,
        border = BorderStroke(1.dp, palette.border.copy(alpha = 0.65f)), shadowElevation = 2.dp,
    ) {
        Column(Modifier.padding(padding), verticalArrangement = Arrangement.spacedBy(12.dp), content = content)
    }
}

@Composable
fun PrimaryButton(text: String, enabled: Boolean = true, busy: Boolean = false, onClick: () -> Unit) {
    val active = enabled && !busy
    val fill = if (enabled) Brand.primary else Brush.linearGradient(List(2) { palette.textSecondary.copy(alpha = 0.45f) })
    Box(
        Modifier.fillMaxWidth().heightIn(min = 52.dp).clip(Small).background(fill)
            .clickable(enabled = active, role = Role.Button, onClick = onClick).padding(horizontal = 16.dp),
        contentAlignment = Alignment.Center,
    ) {
        if (busy) CircularProgressIndicator(Modifier.size(22.dp), color = Color.White, strokeWidth = 2.dp)
        else Text(text, color = Color.White.copy(alpha = if (enabled) 1f else 0.8f), fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
fun OutlineButton(text: String, icon: ImageVector? = null, onClick: () -> Unit) {
    OutlinedButton(
        onClick, Modifier.fillMaxWidth().heightIn(min = 50.dp), shape = Small,
        border = BorderStroke(1.5.dp, palette.accent),
        colors = ButtonDefaults.outlinedButtonColors(containerColor = palette.surface, contentColor = palette.accent),
    ) {
        if (icon != null) {
            Icon(icon, null, Modifier.size(20.dp))
            Spacer(Modifier.width(8.dp))
        }
        Text(text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
fun SectionHeader(title: String, subtitle: String? = null) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, Modifier.semantics { heading() }, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        if (subtitle != null) Caption(subtitle, size = 15)
    }
}

@Composable
fun LargeTitle(text: String) =
    Text(text, Modifier.semantics { heading() }, fontSize = 30.sp, lineHeight = 36.sp, fontWeight = FontWeight.Bold)

@Composable
fun Caption(text: String, modifier: Modifier = Modifier, size: Int = 13, color: Color = palette.textSecondary, align: TextAlign? = null, maxLines: Int = Int.MAX_VALUE) =
    Text(text, modifier, color = color, fontSize = size.sp, lineHeight = (size * 1.35f).sp, textAlign = align, maxLines = maxLines, overflow = TextOverflow.Ellipsis)

@Composable
fun IconText(icon: ImageVector, text: String, color: Color = palette.text, size: Int = 15, weight: FontWeight = FontWeight.Medium, maxLines: Int = 1) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, Modifier.size((size + 3).dp), tint = color)
        Text(text, color = color, fontSize = size.sp, fontWeight = weight, maxLines = maxLines, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
fun ProgressSteps(step: Int, total: Int = 4) {
    Column(
        Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "Step $step of $total" },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (i in 1..total) {
                val color = if (i == step) Brand.berry else if (i < step) Brand.orange else palette.border
                Box(Modifier.size(10.dp).background(color, CircleShape))
                if (i < total) Box(Modifier.size(32.dp, 2.dp).background(if (i < step) Brand.orange else palette.border))
            }
        }
        Text("STEP $step OF $total", color = palette.accent, fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp)
    }
}

@Composable
fun Pill(label: String, color: Color) {
    Text(
        label, Modifier.background(color.copy(alpha = 0.16f), CircleShape).padding(horizontal = 12.dp, vertical = 6.dp),
        color = color, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1,
    )
}

@Composable
fun ChoiceChip(label: String, selected: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val base = modifier.heightIn(min = 48.dp).clip(Small)
    Row(
        (if (selected) base.background(Brand.primary) else base.background(palette.surface).border(1.dp, palette.border, Small))
            .semantics { this.selected = selected }
            .clickable(role = Role.RadioButton, onClick = onClick).padding(horizontal = 12.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val color = if (selected) Color.White else palette.text
        Text(label, Modifier.weight(1f, fill = false), color = color, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        if (selected) Icon(Icons.Filled.CheckCircle, null, Modifier.size(16.dp), tint = color)
    }
}

@Composable
fun IconTile(icon: ImageVector, color: Color, size: Dp = 40.dp) {
    Box(Modifier.size(size).background(color.copy(alpha = 0.15f), RoundedCornerShape(size * 0.3f)), contentAlignment = Alignment.Center) {
        Icon(icon, null, Modifier.size(size * 0.54f), tint = color)
    }
}

@Composable
fun SegmentedProgress(fraction: Float, segments: Int = 12) {
    val filled = ceil(fraction * segments).toInt()
    Row(
        Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "Progress ${(fraction * 100).toInt()} percent" },
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        repeat(segments) { i ->
            val color = if (i >= filled) palette.border else if (i < segments / 2) Brand.coral else Brand.mint
            Box(Modifier.weight(1f).height(6.dp).background(color, CircleShape))
        }
    }
}

@Composable
fun Stepper(label: String, value: Int, range: IntRange, step: Int = 1, fontSize: Int = 16, onChange: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), fontSize = fontSize.sp, fontWeight = FontWeight.SemiBold)
        Row(Modifier.background(palette.background, Small).border(1.dp, palette.border, Small)) {
            IconButton({ onChange((value - step).coerceIn(range)) }, enabled = value > range.first) { Icon(Icons.Filled.Remove, "Less") }
            IconButton({ onChange((value + step).coerceIn(range)) }, enabled = value < range.last) { Icon(Icons.Filled.Add, "More") }
        }
    }
}

@Composable
fun Field(value: String, placeholder: String, modifier: Modifier = Modifier, leading: ImageVector? = null, trailing: (@Composable () -> Unit)? = null, onChange: (String) -> Unit) {
    OutlinedTextField(
        value, onChange, modifier.fillMaxWidth(), singleLine = true, shape = Small,
        placeholder = { Text(placeholder) },
        leadingIcon = leading?.let { { Icon(it, null) } },
        trailingIcon = trailing,
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
        colors = OutlinedTextFieldDefaults.colors(
            focusedContainerColor = palette.background, unfocusedContainerColor = palette.background,
            unfocusedBorderColor = palette.border, focusedBorderColor = Brand.berry,
        ),
    )
}

/** Editable, reorderable task list shared by event review and templates. */
@Composable
fun TaskEditor(tasks: List<TaskDefinition>, onChange: (List<TaskDefinition>) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        tasks.forEachIndexed { index, task ->
            key(task.id) {
                fun replace(new: TaskDefinition) = onChange(tasks.map { if (it.id == new.id) new else it })
                fun swap(other: Int) = onChange(tasks.toMutableList().also { it[index] = tasks[other]; it[other] = task })
                Card(padding = 12.dp) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        val color = listOf(Brand.berry, Brand.coralDeep, Brand.orange, Brand.mintDeep, Brand.cobalt)[(index + 1) % 5]
                        Box(Modifier.size(30.dp).background(color, CircleShape), contentAlignment = Alignment.Center) {
                            Text("${index + 1}", color = Color.White, fontWeight = FontWeight.Bold)
                        }
                        Field(task.name, "Task name", Modifier.weight(1f)) { replace(task.copy(name = it)) }
                        OverflowMenu("Task actions") { close ->
                            MenuItem("Move up", Icons.Filled.ArrowUpward, enabled = index > 0) { close(); swap(index - 1) }
                            MenuItem("Move down", Icons.Filled.ArrowDownward, enabled = index < tasks.lastIndex) { close(); swap(index + 1) }
                            MenuItem("Delete", Icons.Filled.Delete, color = Brand.destructive) { close(); onChange(tasks - task) }
                        }
                    }
                    Stepper("${task.minutes} min", task.minutes, 1..240, fontSize = 15) { replace(task.copy(minutes = it)) }
                }
            }
        }
        Spacer(Modifier.height(4.dp))
        OutlineButton("Add task", Icons.Filled.Add) { onChange(tasks + TaskDefinition(name = "New task", minutes = 10)) }
    }
}

@Composable
fun OverflowMenu(description: String, tint: Color = palette.textSecondary, items: @Composable ColumnScope.(close: () -> Unit) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton({ open = true }) { Icon(Icons.Filled.MoreVert, description, tint = tint) }
        DropdownMenu(open, { open = false }, containerColor = palette.elevated) { items { open = false } }
    }
}

@Composable
fun MenuItem(text: String, icon: ImageVector? = null, enabled: Boolean = true, color: Color = palette.text, onClick: () -> Unit) {
    DropdownMenuItem(
        text = { Text(text) }, onClick = onClick, enabled = enabled,
        leadingIcon = icon?.let { { Icon(it, null) } },
        colors = MenuDefaults.itemColors(textColor = color, leadingIconColor = color),
    )
}

@Composable
fun MessageDialog(title: String, message: String, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onDismiss) { Text("OK") } },
        title = { Text(title) }, text = { Text(message) },
    )
}
