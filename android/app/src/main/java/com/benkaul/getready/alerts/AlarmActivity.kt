package com.benkaul.getready.alerts

import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.net.toUri
import com.benkaul.getready.app
import com.benkaul.getready.ui.AlarmScreen
import com.benkaul.getready.ui.GetReadyTheme

/** Shown over the lock screen when a task runs out. */
class AlarmActivity : ComponentActivity() {
    private var current by mutableStateOf(Intent())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        current = intent
        setContent {
            GetReadyTheme {
                BackHandler(onBack = ::stop)
                AlarmScreen(taskName = current.getStringExtra(EXTRA_TASK).orEmpty(), onStop = ::stop)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        current = intent
    }

    private fun stop() {
        current.data?.lastPathSegment?.let { app.notifications.cancelAlert(it, AlertRole.EXPIRATION) }
        finish()
    }

    companion object {
        private const val EXTRA_TASK = "task"

        fun intent(context: Context, checkpointId: String, taskName: String): Intent =
            Intent(context, AlarmActivity::class.java)
                .setData("getready://alarm/$checkpointId".toUri())
                .putExtra(EXTRA_TASK, taskName)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}
