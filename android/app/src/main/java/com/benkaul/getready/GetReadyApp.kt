package com.benkaul.getready

import android.app.Application
import android.content.Context
import com.benkaul.getready.alerts.AlertScheduler
import com.benkaul.getready.alerts.Notifications
import com.benkaul.getready.data.Preferences
import com.benkaul.getready.data.Store
import com.benkaul.getready.travel.TravelService
import java.io.File

class GetReadyApp : Application() {
    lateinit var store: Store private set
    lateinit var preferences: Preferences private set
    lateinit var notifications: Notifications private set
    lateinit var alerts: AlertScheduler private set
    lateinit var travel: TravelService private set

    override fun onCreate() {
        super.onCreate()
        store = Store(File(filesDir, "getready.json"))
        preferences = Preferences(this)
        notifications = Notifications(this)
        alerts = AlertScheduler(this, store, preferences, notifications)
        travel = TravelService(this)
    }
}

val Context.app: GetReadyApp get() = applicationContext as GetReadyApp
