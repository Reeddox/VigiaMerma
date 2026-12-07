package cl.vigiamerma.vigiamerma

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        crearCanalAlertas()
    }

    /**
     * Canal "Alertas" para las notificaciones push (RF-40), con importancia alta para que
     * aparezcan en la parte superior de la pantalla. Es el canal que indican la API y el ETL
     * (channel_id = "alertas") y el predeterminado del AndroidManifest.
     */
    private fun crearCanalAlertas() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val canal = NotificationChannel("alertas", "Alertas", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Instrucciones de la jefatura y productos en riesgo alto de sus áreas"
        }
        getSystemService(NotificationManager::class.java).createNotificationChannel(canal)
    }
}
