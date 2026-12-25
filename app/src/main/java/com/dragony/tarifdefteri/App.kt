package com.dragony.tarifdefteri

import android.app.Application
import com.dragony.tarifdefteri.data.TarifPrefs

/** Startup: light/dark mode. Recipes load (and the samples are added) on first use. */
class App : Application() {
    override fun onCreate() {
        super.onCreate()
        TarifPrefs.applyNightMode(this)
    }
}
