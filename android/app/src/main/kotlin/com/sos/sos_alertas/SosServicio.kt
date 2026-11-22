package com.sos.sos_alertas

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

// Servicio en primer plano: mantiene viva la app (y la conexion Bluetooth con el boton)
// con la pantalla apagada o la app en segundo plano.
class SosServicio : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val canalId = "sos_servicio"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(
                NotificationChannel(canalId, "SOS Alertas activo", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val abrir = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, canalId)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(this)
        }
        val noti = builder
            .setContentTitle("SOS Alertas activo")
            .setContentText("Escuchando el botón de alerta")
            .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
            .setContentIntent(abrir)
            .setOngoing(true)
            .build()

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                var tipo = 0
                val bt = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                        checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
                if (bt) tipo = tipo or ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
                val ubic = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
                        checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                if (ubic) tipo = tipo or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
                startForeground(1, noti, tipo)
            } else {
                startForeground(1, noti)
            }
        } catch (e: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }
}