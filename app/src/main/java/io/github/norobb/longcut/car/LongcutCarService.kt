package io.github.norobb.longcut.car

import androidx.car.app.CarAppService
import androidx.car.app.Session
import androidx.car.app.SessionInfo
import androidx.car.app.validation.HostValidator

class LongcutCarService : CarAppService() {
    // The library's list, only called "sample": Android Auto (the Desktop Head Unit runs through it) and Automotive OS.
    // Debug builds are published too, so they do not let every app in either.
    override fun createHostValidator(): HostValidator =
        HostValidator.Builder(this).addAllowedHosts(androidx.car.app.R.array.hosts_allowlist_sample).build()

    // Hosts before API 6 end up here too; the library fills in the main display.
    override fun onCreateSession(sessionInfo: SessionInfo): Session =
        if (sessionInfo.displayType == SessionInfo.DISPLAY_TYPE_CLUSTER) LongcutClusterSession() else LongcutCarSession()
}
