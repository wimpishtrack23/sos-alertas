package com.sos.sos_alertas

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.IBinder
import android.telephony.SmsManager
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

// Servicio en primer plano: mantiene viva la app y, con la app cerrada, conecta el boton
// y manda el SOS por SMS.
class SosServicio : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    @Volatile private var hilo: Thread? = null
    @Volatile private var ultimaAlerta = 0L
    private val patron = Regex("""^\W*(A|SOS)(?:\s*,\s*\d+)?\W*$""", RegexOption.IGNORE_CASE)
    private val escucha: (String) -> Unit = { l ->
        if (!SosBt.appViva && patron.matches(l)) Thread { alerta() }.start()
    }

    private fun prefs() = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    private fun tiene(p: String) = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun puedeBt(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                (tiene(Manifest.permission.BLUETOOTH_CONNECT) && tiene(Manifest.permission.BLUETOOTH_SCAN))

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
        arrancarHilo()
        return START_STICKY
    }

    override fun onDestroy() {
        hilo?.interrupt()
        hilo = null
        SosBt.escuchas.remove(escucha)
        super.onDestroy()
    }

    // Con la app cerrada: conecta al boton guardado cada 6 s.
    private fun arrancarHilo() {
        if (hilo != null) return
        if (!SosBt.escuchas.contains(escucha)) SosBt.escuchas.add(escucha)
        hilo = Thread {
            while (!Thread.currentThread().isInterrupted) {
                try {
                    val auto = prefs().getBoolean("flutter.btAuto", true)
                    if (auto && !SosBt.appViva && !SosBt.conectado() && puedeBt() &&
                        getSystemService(android.bluetooth.BluetoothManager::class.java).adapter?.isEnabled == true) {
                        val dir = prefs().getString("flutter.btDireccion", null)
                        if (dir != null) {
                            val err = SosBt.conectar(this, dir)
                            Log.d("Sos", "reconectar: " + (err ?: "OK"))
                        }
                    }
                } catch (_: Exception) {
                }
                try { Thread.sleep(6000) } catch (_: InterruptedException) { break }
            }
        }
        hilo!!.start()
    }

    private fun numero(t: String): String {
        val d = t.filter { it.isDigit() || it == '+' }
        return if (Regex("^[0-9]{10}$").matches(d)) "+52$d" else d
    }

    private fun ubicacion(): Pair<Double, Double>? {
        if (!tiene(Manifest.permission.ACCESS_FINE_LOCATION) && !tiene(Manifest.permission.ACCESS_COARSE_LOCATION)) return null
        val lm = getSystemService(LocationManager::class.java)
        var mejor: Location? = null
        for (prov in listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER)) {
            try {
                val l = lm.getLastKnownLocation(prov)
                if (l != null && (mejor == null || l.time > mejor.time)) mejor = l
            } catch (_: Exception) {
            }
        }
        val m = mejor ?: return null
        return Pair(m.latitude, m.longitude)
    }

    private fun sms(num: String, texto: String) {
        val s = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(SmsManager::class.java)
        } else {
            @Suppress("DEPRECATION") SmsManager.getDefault()
        }
        s.sendMultipartTextMessage(num, null, s.divideMessage(texto), null, null)
    }

    private fun avisar(titulo: String, texto: String) {
        val nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel("sos_resultado", "Resultado del SOS", NotificationManager.IMPORTANCE_HIGH)
            )
        }
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, "sos_resultado")
        } else {
            @Suppress("DEPRECATION") Notification.Builder(this)
        }
        nm.notify(
            2,
            b.setContentTitle(titulo).setContentText(texto)
                .setSmallIcon(android.R.drawable.stat_notify_error).setAutoCancel(true).build()
        )
    }

    // Publica el evento en la coleccion "eventos" (la que lee la app del llavero) por REST.
    private fun publicar(simulacro: Boolean, pos: Pair<Double, Double>?) {
        try {
            val fmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
            fmt.timeZone = TimeZone.getTimeZone("UTC")
            val campos = JSONObject()
            campos.put("tipo", JSONObject().put("stringValue", "alerta"))
            campos.put("ts", JSONObject().put("timestampValue", fmt.format(Date())))
            campos.put("origen", JSONObject().put("stringValue", "sos_alertas"))
            campos.put("simulacro", JSONObject().put("booleanValue", simulacro))
            if (pos != null) {
                campos.put("lat", JSONObject().put("doubleValue", pos.first))
                campos.put("lon", JSONObject().put("doubleValue", pos.second))
            }
            val cuerpo = JSONObject().put("fields", campos).toString()
            val url = URL("https://firestore.googleapis.com/v1/projects/llavero-emociones/databases/(default)/documents/eventos?key=AIzaSyDM2kSZR-GQbuqI2yO2XQAugwQrD4yVqNY")
            val c = url.openConnection() as HttpURLConnection
            c.requestMethod = "POST"
            c.connectTimeout = 8000
            c.readTimeout = 8000
            c.doOutput = true
            c.setRequestProperty("Content-Type", "application/json")
            c.outputStream.use { it.write(cuerpo.toByteArray()) }
            Log.d("Sos", "eventos HTTP " + c.responseCode)
            c.disconnect()
        } catch (e: Exception) {
            Log.d("Sos", "eventos: " + e.message)
        }
    }

    // Alerta con la app cerrada: solo SMS (Android no deja llamar desde un servicio).
    private fun alerta() {
        synchronized(this) {
            val ahora = System.currentTimeMillis()
            if (ahora - ultimaAlerta < 60_000L) return
            ultimaAlerta = ahora
        }
        val p = prefs()
        if (!p.getBoolean("flutter.consentimiento", false)) {
            avisar("SOS no enviado", "Abre la app y acepta el consentimiento.")
            return
        }
        val simulacro = p.getBoolean("flutter.simulacro", false)
        if (!simulacro && !tiene(Manifest.permission.SEND_SMS)) {
            avisar("SOS no enviado", "Falta el permiso de SMS. Abre la app y concédelo.")
            return
        }
        val pos = ubicacion()
        val enlace = if (pos == null) "(ubicación no disponible)" else "https://www.google.com/maps?q=${pos.first},${pos.second}"

        var total = 0
        var ok = 0
        try {
            val arr = JSONArray(p.getString("flutter.contactos", null) ?: "[]")
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                if (!o.optBoolean("activo", true)) continue
                if (o.optString("categoria") == "policia") continue
                val num = numero(o.optString("telefono"))
                if (num.isEmpty()) continue
                total++
                if (simulacro) { ok++; continue }
                val texto = o.optString("mensaje", "Necesito ayuda. Esta es mi ubicación actual: [enlace al mapa]")
                    .replace("[enlace al mapa]", enlace)
                var enviado = false
                for (k in 0 until 3) {
                    if (enviado) break
                    try { sms(num, texto); enviado = true } catch (_: Exception) { Thread.sleep(2000) }
                }
                if (enviado) ok++
            }
        } catch (e: Exception) {
            Log.d("Sos", "contactos: " + e.message)
        }
        publicar(simulacro, pos)
        if (total == 0) {
            avisar("SOS no enviado", "No hay contactos activos guardados.")
        } else {
            avisar(if (simulacro) "SOS (simulacro)" else "SOS enviado", "SMS enviados: " + ok + " de " + total)
        }
    }
}