package com.sos.sos_alertas

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.telephony.SmsManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.OutputStream
import java.util.UUID

// Bluetooth clasico (SPP), igual que Serial Bluetooth Terminal.
class MainActivity : FlutterActivity() {
    private val canal = "sos/bt"
    private val canalEventos = "sos/bt_eventos"
    private val sppUuid: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val main = Handler(Looper.getMainLooper())

    @Volatile private var socket: BluetoothSocket? = null
    @Volatile private var salida: OutputStream? = null
    private var sink: EventChannel.EventSink? = null
    private var permisoPendiente: MethodChannel.Result? = null
    private var permisoEnvioPendiente: MethodChannel.Result? = null
    private var contactoPendiente: MethodChannel.Result? = null

    private fun adaptador(): BluetoothAdapter? =
        (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

    // Android 12+ pide BLUETOOTH_CONNECT y BLUETOOTH_SCAN (cancelDiscovery usa SCAN)
    private fun tienePermiso(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                (checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED &&
                        checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED)

    private fun cerrar() {
        try { socket?.close() } catch (_: Exception) {}
        socket = null
        salida = null
    }

    private fun pedirPermiso(result: MethodChannel.Result) {
        if (tienePermiso()) {
            result.success(true)
            return
        }
        permisoPendiente = result
        requestPermissions(
            arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN),
            77
        )
    }

    // SMS y llamadas (para enviar la alerta de verdad)
    private fun pedirPermisosEnvio(result: MethodChannel.Result) {
        val faltan = listOf(Manifest.permission.SEND_SMS, Manifest.permission.CALL_PHONE)
            .filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (faltan.isEmpty()) {
            result.success(true)
            return
        }
        permisoEnvioPendiente = result
        requestPermissions(faltan.toTypedArray(), 78)
    }

    private fun enviarSms(numero: String, texto: String) {
        val sms = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(SmsManager::class.java)
        } else {
            @Suppress("DEPRECATION") SmsManager.getDefault()
        }
        sms.sendMultipartTextMessage(numero, null, sms.divideMessage(texto), null, null)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 77) {
            val ok = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            permisoPendiente?.success(ok)
            permisoPendiente = null
        }
        if (requestCode == 78) {
            val ok = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            permisoEnvioPendiente?.success(ok)
            permisoEnvioPendiente = null
        }
    }

    // Resultado del selector de contactos del celular (no necesita permiso de contactos)
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 91) return
        val r = contactoPendiente ?: return
        contactoPendiente = null
        val uri = data?.data
        if (resultCode != android.app.Activity.RESULT_OK || uri == null) {
            r.success(null)
            return
        }
        try {
            val columnas = arrayOf(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER
            )
            var datos: Map<String, String>? = null
            contentResolver.query(uri, columnas, null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    datos = mapOf("nombre" to (c.getString(0) ?: ""), "telefono" to (c.getString(1) ?: ""))
                }
            }
            r.success(datos)
        } catch (e: Exception) {
            r.error("contacto", e.message ?: "no se pudo leer el contacto", null)
        }
    }

    // Servicio en primer plano: mantiene la app viva con la pantalla apagada
    private fun iniciarServicio() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 79)
        }
        val i = Intent(this, SosServicio::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(i) else startService(i)
    }

    private fun conectar(direccion: String, result: MethodChannel.Result) {
        Thread {
            var s: BluetoothSocket? = null
            try {
                val ad = adaptador() ?: throw Exception("Este celular no tiene Bluetooth")
                try { ad.cancelDiscovery() } catch (_: SecurityException) {}
                cerrar()
                s = ad.getRemoteDevice(direccion).createRfcommSocketToServiceRecord(sppUuid)
                s.connect()
            } catch (e: Exception) {
                try { s?.close() } catch (_: Exception) {}
                main.post { result.error("conexion", e.message ?: "fallo la conexion", null) }
                return@Thread
            }
            val sock = s!!
            socket = sock
            salida = sock.outputStream
            main.post { result.success(true) }
            leer(sock)
        }.start()
    }

    private fun leer(s: BluetoothSocket) {
        val buf = ByteArray(256)
        val linea = StringBuilder()
        try {
            val entrada = s.inputStream
            while (true) {
                val n = entrada.read(buf)
                if (n < 0) break
                for (i in 0 until n) {
                    val c = buf[i].toInt().toChar()
                    if (c == '\n') {
                        val t = linea.toString().trim()
                        linea.setLength(0)
                        if (t.isNotEmpty()) main.post { sink?.success(t) }
                    } else {
                        linea.append(c)
                    }
                }
            }
        } catch (_: Exception) {
        }
        if (socket === s) {
            cerrar()
            main.post { sink?.success("#DESCONECTADO") }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, canalEventos).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(args: Any?, events: EventChannel.EventSink?) { sink = events }
                override fun onCancel(args: Any?) { sink = null }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canal).setMethodCallHandler { call, result ->
            when (call.method) {
                "permiso" -> pedirPermiso(result)
                "permisosEnvio" -> pedirPermisosEnvio(result)
                "sms" -> {
                    val numero = call.argument<String>("numero") ?: ""
                    val texto = call.argument<String>("texto") ?: ""
                    try {
                        enviarSms(numero, texto)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("sms", e.message ?: "no se pudo enviar el SMS", null)
                    }
                }
                "llamar" -> {
                    val numero = call.argument<String>("numero") ?: ""
                    try {
                        startActivity(Intent(Intent.ACTION_CALL, Uri.parse("tel:" + Uri.encode(numero))))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("llamada", e.message ?: "no se pudo llamar", null)
                    }
                }
                "elegirContacto" -> {
                    if (contactoPendiente != null) {
                        result.error("ocupado", "Ya hay una selección en curso", null)
                    } else {
                        contactoPendiente = result
                        try {
                            startActivityForResult(
                                Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI),
                                91
                            )
                        } catch (e: Exception) {
                            contactoPendiente = null
                            result.error("contacto", e.message ?: "no se pudo abrir los contactos", null)
                        }
                    }
                }
                "iniciarServicio" -> {
                    try {
                        iniciarServicio()
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("servicio", e.message ?: "no se pudo iniciar el servicio", null)
                    }
                }
                "detenerServicio" -> {
                    stopService(Intent(this, SosServicio::class.java))
                    result.success(true)
                }
                "encendido" -> result.success(adaptador()?.isEnabled == true)
                "emparejados" -> {
                    try {
                        val lista = adaptador()?.bondedDevices?.map {
                            mapOf("nombre" to (it.name ?: ""), "direccion" to it.address)
                        } ?: emptyList()
                        result.success(lista)
                    } catch (e: SecurityException) {
                        result.error("permiso", "Falta el permiso de Bluetooth", null)
                    }
                }
                "conectar" -> {
                    val dir = call.argument<String>("direccion")
                    if (dir == null) result.error("args", "Falta la direccion", null) else conectar(dir, result)
                }
                "enviar" -> {
                    val texto = call.argument<String>("texto") ?: ""
                    val o = salida
                    if (o == null) {
                        result.success(false)
                    } else {
                        try {
                            o.write(texto.toByteArray())
                            o.flush()
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                }
                "desconectar" -> {
                    cerrar()
                    result.success(true)
                }
                "ajustes" -> {
                    startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}