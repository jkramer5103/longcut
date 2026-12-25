package io.github.norobb.longcut.car

import androidx.car.app.CarAppService
import androidx.car.app.validation.HostValidator
import io.github.norobb.longcut.BuildConfig

class LongcutCarService : CarAppService() {
    override fun createHostValidator(): HostValidator =
        if (BuildConfig.DEBUG) HostValidator.ALLOW_ALL_HOSTS_VALIDATOR
        // Die Liste der Bibliothek; „sample“ heißt sie nur so.
        else HostValidator.Builder(this).addAllowedHosts(androidx.car.app.R.array.hosts_allowlist_sample).build()

    override fun onCreateSession() = LongcutCarSession()
}
