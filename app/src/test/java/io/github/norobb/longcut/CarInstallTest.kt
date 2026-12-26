package io.github.norobb.longcut

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CarInstallTest {
    @Test fun onlyTheSystemInstallerNamingPlayGetsIntoTheCar() {
        val system = "com.android.packageinstaller"
        assertTrue(carAccepts(system, "com.android.vending", system))
        assertTrue(carAccepts("com.android.vending", "com.android.vending", system))
        // `pm install -i`, a file manager, a plain update.
        assertFalse(carAccepts("com.android.shell", "com.android.vending", system))
        assertFalse(carAccepts(system, system, system))
        assertFalse(carAccepts(system, null, system))
        assertFalse(carAccepts(null, "com.android.vending", null))
    }

    @Test fun theNextStepIsTheFirstOneMissing() {
        assertEquals(CarStep.ON, carStep(true, false, false, false, false))
        assertEquals(CarStep.GET_SHIZUKU, carStep(false, false, false, false, false))
        assertEquals(CarStep.START_SHIZUKU, carStep(false, true, false, false, false))
        assertEquals(CarStep.ALLOW, carStep(false, true, true, false, false))
        assertEquals(CarStep.ALLOW_THERE, carStep(false, true, true, false, true))
        assertEquals(CarStep.READY, carStep(false, true, true, true, false))
    }
}
