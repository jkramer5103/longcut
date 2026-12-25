package app.umweg

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import app.umweg.ui.AppModel
import app.umweg.ui.Root
import app.umweg.ui.UmwegTheme

class MainActivity : ComponentActivity() {
    private val model by viewModels<AppModel>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { UmwegTheme { Root(model) } }
    }

    override fun onStart() { super.onStart(); model.locate(true) }
    override fun onStop() { model.locate(false); super.onStop() }
}
