// SPDX-License-Identifier: AGPL-3.0-or-later
package de.deskilo.app

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * This phone or tablet as the host of a board on its USB port: the board's
 * CDC-ACM port, opened with the person's leave, its bytes relayed as they
 * are, in both directions. Android's USB host API only, no library.
 *
 * Dart (`deskilo/usb_serial`) lists the ports (`list`), asks for one
 * (`request` → granted / refused / failed; granted leaves it open), starts
 * reading it (`start`), writes to it (`write`, answered once written) and
 * closes it (`close`). `deskilo/usb_serial/devices` sends the port list
 * whenever a cable is plugged in or pulled; `deskilo/usb_serial/bytes`
 * sends `{path, bytes}` as they arrive and `{path, end}` when a port ends.
 *
 * A port is a device with a CDC data interface carrying a bulk IN and a
 * bulk OUT endpoint: the ESP32 family's USB-Serial/JTAG and native USB CDC.
 * USB-UART bridges that need their vendor's requests (CP210x, CH34x) are
 * not listed.
 *
 * Bounded: the bytes read and not yet handed to Dart stop the reading (the
 * board's USB then holds them back), and the bytes queued for writing past
 * [MAX_WRITING] are refused.
 */
class UsbSerialHost(private val activity: Activity) {
    // Looked up on first use: an Activity has no system services before onCreate(),
    // and MainActivity builds this host as a field (Android boot check, master red 19 Dec).
    private val usb by lazy { activity.getSystemService(Context.USB_SERVICE) as UsbManager }
    private val main = Handler(Looper.getMainLooper())
    private val ports = HashMap<String, CdcAcmPort>()
    private val asking = HashMap<String, MutableList<MethodChannel.Result>>()
    private var devicesSink: EventChannel.EventSink? = null
    private var bytesSink: EventChannel.EventSink? = null
    private var registered = false

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                ACTION_PERMISSION -> answered(intent)
                UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                    deviceOf(intent)?.deviceName?.let { ports.remove(it)?.close() }
                    refresh()
                }
                UsbManager.ACTION_USB_DEVICE_ATTACHED -> refresh()
            }
        }
    }

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            when (call.method) {
                "list" -> result.success(paths())
                "request" -> if (path == null) result.error("bad_args", "path required", null) else request(path, result)
                "start" -> {
                    val port = path?.let { ports[it] }
                    if (port == null) {
                        result.error("not_open", "the port is not open", null)
                    } else {
                        port.start()
                        result.success(true)
                    }
                }
                "write" -> {
                    val port = path?.let { ports[it] }
                    val bytes = call.argument<ByteArray>("bytes")
                    if (port == null || bytes == null) {
                        result.error("not_open", "the port is not open", null)
                    } else {
                        port.write(bytes, result)
                    }
                }
                "close" -> {
                    path?.let { ports.remove(it)?.close() }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, DEVICES).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                devicesSink = events
                events.success(paths())
            }

            override fun onCancel(arguments: Any?) {
                devicesSink = null
            }
        })
        EventChannel(messenger, BYTES).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                bytesSink = events
            }

            override fun onCancel(arguments: Any?) {
                bytesSink = null
            }
        })
        val filter = IntentFilter().apply {
            addAction(ACTION_PERMISSION)
            addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
            addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
        }
        // only this app sends the permission answer (its own PendingIntent); the plug events come from the system
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            activity.registerReceiver(receiver, filter)
        }
        registered = true
    }

    /** The activity ends: every port closes, the receiver goes. */
    fun detach() {
        for (port in ports.values) port.close()
        ports.clear()
        for (waiting in asking.values) waiting.forEach { it.success(FAILED) }
        asking.clear()
        if (registered) {
            runCatching { activity.unregisterReceiver(receiver) }
            registered = false
        }
    }

    /** A board plugged in while the app runs, or the app opened by plugging it: the list is sent again. */
    fun refresh() {
        devicesSink?.success(paths())
    }

    private fun paths(): List<String> =
        usb.deviceList.values.filter { cdcOf(it) != null }.map { it.deviceName }.sorted()

    private fun request(path: String, result: MethodChannel.Result) {
        if (ports.containsKey(path)) return result.success(GRANTED)
        val device = usb.deviceList[path]
        if (device == null || cdcOf(device) == null) return result.success(FAILED)
        if (usb.hasPermission(device)) return result.success(if (open(device)) GRANTED else FAILED)
        val waiting = asking.getOrPut(path) { mutableListOf() }
        waiting.add(result)
        if (waiting.size > 1) return // already asked: one dialog, every caller answered by it
        // the USB service writes the device and the answer into the intent, so it must stay mutable where Android
        // makes intents immutable by default; it names this app's package, so only this app receives it
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val intent = Intent(ACTION_PERMISSION).setPackage(activity.packageName)
        usb.requestPermission(device, PendingIntent.getBroadcast(activity, 0, intent, flags))
    }

    private fun answered(intent: Intent) {
        val device = deviceOf(intent) ?: return
        val waiting = asking.remove(device.deviceName) ?: return
        val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
        val answer = when {
            !granted -> REFUSED
            open(device) -> GRANTED
            else -> FAILED
        }
        waiting.forEach { it.success(answer) }
    }

    private fun open(device: UsbDevice): Boolean {
        val cdc = cdcOf(device) ?: return false
        val connection = usb.openDevice(device) ?: return false
        val port = CdcAcmPort.open(device.deviceName, connection, cdc, main, ::sendBytes, ::sendEnd)
        if (port == null) {
            connection.close()
            return false
        }
        ports[device.deviceName] = port
        return true
    }

    private fun sendBytes(path: String, bytes: ByteArray) {
        bytesSink?.success(mapOf("path" to path, "bytes" to bytes))
    }

    private fun sendEnd(path: String) {
        ports.remove(path)?.close()
        bytesSink?.success(mapOf("path" to path, "end" to true))
    }

    @Suppress("DEPRECATION")
    private fun deviceOf(intent: Intent): UsbDevice? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
        } else {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
        }

    companion object {
        private const val CHANNEL = "deskilo/usb_serial"
        private const val DEVICES = "deskilo/usb_serial/devices"
        private const val BYTES = "deskilo/usb_serial/bytes"
        private const val ACTION_PERMISSION = "de.deskilo.app.USB_PERMISSION"
        private const val GRANTED = "granted"
        private const val REFUSED = "refused"
        private const val FAILED = "failed"
    }
}

/** The interfaces of a CDC-ACM port: its control interface when it has one, its data interface and that one's ends. */
class Cdc(val control: UsbInterface?, val data: UsbInterface, val bulkIn: UsbEndpoint, val bulkOut: UsbEndpoint)

/** The device's CDC-ACM port, or null when it has none (a bridge that needs its vendor's requests). */
fun cdcOf(device: UsbDevice): Cdc? {
    var control: UsbInterface? = null
    for (i in 0 until device.interfaceCount) {
        val itf = device.getInterface(i)
        if (control == null && itf.interfaceClass == UsbConstants.USB_CLASS_COMM && itf.interfaceSubclass == ACM_SUBCLASS) {
            control = itf
        }
    }
    for (i in 0 until device.interfaceCount) {
        val itf = device.getInterface(i)
        if (itf.interfaceClass != UsbConstants.USB_CLASS_CDC_DATA) continue
        var bulkIn: UsbEndpoint? = null
        var bulkOut: UsbEndpoint? = null
        for (e in 0 until itf.endpointCount) {
            val ep = itf.getEndpoint(e)
            if (ep.type != UsbConstants.USB_ENDPOINT_XFER_BULK) continue
            if (ep.direction == UsbConstants.USB_DIR_IN) bulkIn = bulkIn ?: ep else bulkOut = bulkOut ?: ep
        }
        if (bulkIn != null && bulkOut != null) return Cdc(control, itf, bulkIn, bulkOut)
    }
    return null
}

private const val ACM_SUBCLASS = 2

/** The bytes read and not yet taken by Dart, past which reading waits. */
private const val MAX_IN_FLIGHT = 256 * 1024

/** The bytes waiting to be written, past which a write is refused. */
private const val MAX_WRITING = 64 * 1024

/** One open CDC-ACM port: a reading thread, a writing thread, both ended by [close]. */
class CdcAcmPort private constructor(
    private val path: String,
    private val connection: UsbDeviceConnection,
    private val cdc: Cdc,
    private val main: Handler,
    private val onBytes: (String, ByteArray) -> Unit,
    private val onEnd: (String) -> Unit,
) {
    @Volatile private var running = true
    private var reader: Thread? = null
    private val writer: ExecutorService = Executors.newSingleThreadExecutor()
    private val inFlight = AtomicInteger(0)
    private val writing = AtomicInteger(0)

    fun start() {
        if (reader != null || !running) return
        reader = Thread({ readLoop() }, "usb-serial-read").apply {
            isDaemon = true
            start()
        }
    }

    private fun readLoop() {
        val buf = ByteArray(16 * 1024)
        while (running) {
            // Dart has not taken what was read: the board's USB holds its bytes until it does
            if (inFlight.get() >= MAX_IN_FLIGHT) {
                SystemClock.sleep(5)
                continue
            }
            val began = SystemClock.elapsedRealtime()
            val n = connection.bulkTransfer(cdc.bulkIn, buf, buf.size, READ_TIMEOUT_MS)
            if (n > 0) {
                val bytes = buf.copyOf(n)
                inFlight.addAndGet(n)
                main.post {
                    inFlight.addAndGet(-n)
                    if (running) onBytes(path, bytes)
                }
            } else if (n < 0 && SystemClock.elapsedRealtime() - began < READ_TIMEOUT_MS / 2) {
                // a failure well before the timeout, not a quiet board: the device is gone
                break
            }
        }
        if (running) main.post { onEnd(path) }
    }

    fun write(bytes: ByteArray, result: MethodChannel.Result) {
        if (writing.get() + bytes.size > MAX_WRITING) {
            return result.error("overflow", "writes to the board wait beyond their bound", null)
        }
        writing.addAndGet(bytes.size)
        writer.execute {
            var off = 0
            var error: String? = null
            while (off < bytes.size && running) {
                val n = connection.bulkTransfer(cdc.bulkOut, bytes, off, bytes.size - off, WRITE_TIMEOUT_MS)
                if (n <= 0) {
                    error = "the board took no byte"
                    break
                }
                off += n
            }
            writing.addAndGet(-bytes.size)
            main.post {
                when {
                    error != null -> result.error("write_failed", error, null)
                    off < bytes.size -> result.error("closed", "the port is closed", null)
                    else -> result.success(null)
                }
            }
        }
    }

    fun close() {
        if (!running) return
        running = false
        writer.shutdown()
        reader?.join(READ_TIMEOUT_MS.toLong() * 2)
        cdc.control?.let { connection.releaseInterface(it) }
        connection.releaseInterface(cdc.data)
        connection.close()
    }

    companion object {
        private const val READ_TIMEOUT_MS = 200
        private const val WRITE_TIMEOUT_MS = 1000
        private const val REQUEST_OUT = 0x21 // class request, to the interface
        private const val SET_LINE_CODING = 0x20
        private const val SET_CONTROL_LINE_STATE = 0x22
        private const val DTR = 0x01

        /**
         * Claims the port's interfaces and sets it up as a terminal would: 115200 8N1 (the board's USB port takes
         * any speed), DTR on, RTS off. RTS stays off because the ESP32's USB-Serial/JTAG restarts the chip on it.
         */
        fun open(
            path: String,
            connection: UsbDeviceConnection,
            cdc: Cdc,
            main: Handler,
            onBytes: (String, ByteArray) -> Unit,
            onEnd: (String) -> Unit,
        ): CdcAcmPort? {
            if (!connection.claimInterface(cdc.data, true)) return null
            val control = cdc.control
            if (control != null && connection.claimInterface(control, true)) {
                val baud = 115200
                val coding = byteArrayOf(
                    (baud and 0xFF).toByte(),
                    (baud shr 8 and 0xFF).toByte(),
                    (baud shr 16 and 0xFF).toByte(),
                    (baud shr 24 and 0xFF).toByte(),
                    0, // one stop bit
                    0, // no parity
                    8, // eight data bits
                )
                // a port that refuses either request still carries bytes: the board's own USB port ignores both
                connection.controlTransfer(REQUEST_OUT, SET_LINE_CODING, 0, control.id, coding, coding.size, WRITE_TIMEOUT_MS)
                connection.controlTransfer(REQUEST_OUT, SET_CONTROL_LINE_STATE, DTR, control.id, null, 0, WRITE_TIMEOUT_MS)
            }
            return CdcAcmPort(path, connection, cdc, main, onBytes, onEnd)
        }
    }
}
