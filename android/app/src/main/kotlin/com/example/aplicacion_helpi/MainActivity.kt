package com.proyecto.helpi

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CANAL_METODO = "com.proyecto.helpi/notificaciones"
        private const val CANAL_NOTIFICACIONES_ID = "helpi_notificaciones"
        private const val CANAL_NOTIFICACIONES_NOMBRE = "Notificaciones de Helpi"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        crearCanalNotificaciones()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CANAL_METODO)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "abrirAjustesNotificaciones" -> {
                        val abierto = abrirAjustesNotificaciones()
                        result.success(abierto)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun crearCanalNotificaciones() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val gestor = getSystemService(NotificationManager::class.java) ?: return

        val canal = NotificationChannel(
            CANAL_NOTIFICACIONES_ID,
            CANAL_NOTIFICACIONES_NOMBRE,
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Avisos sobre tus servicios, nuevas solicitudes cercanas y actualizaciones importantes de Helpi."
            enableVibration(true)
            enableLights(true)
            lightColor = Color.parseColor("#087F8C")
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }

        gestor.createNotificationChannel(canal)
    }

    private fun abrirAjustesNotificaciones(): Boolean {
        return try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", packageName, null)
                }
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }
}
