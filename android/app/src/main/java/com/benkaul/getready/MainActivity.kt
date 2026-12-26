package com.benkaul.getready

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.text.format.DateFormat
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.core.net.toUri
import com.benkaul.getready.logic.Clock
import com.benkaul.getready.ui.AppViewModel
import com.benkaul.getready.ui.GetReadyTheme
import com.benkaul.getready.ui.Root
import com.benkaul.getready.ui.Screen

class MainActivity : ComponentActivity() {
    private val model: AppViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) openEvent(intent)
        setContent { GetReadyTheme { Root(model) } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openEvent(intent)
    }

    override fun onResume() {
        super.onResume()
        Clock.is24Hour = DateFormat.is24HourFormat(this)
    }

    private fun openEvent(intent: Intent) {
        val id = intent.data?.takeIf { it.host == "event" }?.lastPathSegment ?: return
        if (app.store.event(id) != null) model.show(Screen.Active(id))
    }

    companion object {
        fun intent(context: Context, eventId: String): Intent =
            Intent(context, MainActivity::class.java).setData("getready://event/$eventId".toUri())
    }
}
