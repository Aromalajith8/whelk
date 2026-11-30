package dev.whelk.whelk_app

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "dev.whelk/usb"
    private val ACTION_USB_PERMISSION = "dev.whelk.whelk_app.USB_PERMISSION"

    private lateinit var usbManager: UsbManager
    private var activeConnection: UsbDeviceConnection? = null
    private var activeDeviceId: Int? = null
    private var pendingResult: MethodChannel.Result? = null

    private val usbReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                ACTION_USB_PERMISSION -> {
                    val device: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                    }
                    val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                    val res = pendingResult
                    pendingResult = null

                    if (granted && device != null) {
                        val fd = openDevice(device)
                        res?.success(fd)
                    } else {
                        res?.error("PERMISSION_DENIED", "User denied USB permission", null)
                    }
                }

                UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                    val detached: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                    }
                    if (detached == null || detached.deviceId == activeDeviceId) {
                        closeActiveConnection()
                    }
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        usbManager = getSystemService(Context.USB_SERVICE) as UsbManager

        val filter = IntentFilter().apply {
            addAction(ACTION_USB_PERMISSION)
            addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(usbReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(usbReceiver, filter)
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "listDevices" -> result.success(getDeviceList())

                    "requestAndOpen" -> {
                        val deviceId = call.argument<Int>("deviceId")
                        val device = usbManager.deviceList.values.firstOrNull { it.deviceId == deviceId }
                        if (device == null) {
                            result.error("NOT_FOUND", "USB device not found", null)
                        } else if (usbManager.hasPermission(device)) {
                            result.success(openDevice(device))
                        } else {
                            pendingResult?.error("CANCELLED", "New USB permission request started", null)
                            pendingResult = result
                            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                PendingIntent.FLAG_MUTABLE
                            } else {
                                0
                            }
                            val permissionIntent = Intent(ACTION_USB_PERMISSION).apply {
                                setPackage(packageName)
                            }
                            val pi = PendingIntent.getBroadcast(this, 0, permissionIntent, flags)
                            usbManager.requestPermission(device, pi)
                        }
                    }

                    "closeDevice" -> {
                        closeActiveConnection()
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun getDeviceList(): Any {
        val resultList = ArrayList<HashMap<String, Any?>>()
        for (dev in usbManager.deviceList.values) {
            val item = HashMap<String, Any?>()
            item["deviceId"] = dev.deviceId
            item["deviceName"] = dev.deviceName
            item["vidPid"] = String.format("%04X:%04X", dev.vendorId, dev.productId)
            item["displayName"] = listOfNotNull(dev.manufacturerName, dev.productName)
                .joinToString(" ")
                .ifBlank { dev.deviceName }
            item["hasPermission"] = usbManager.hasPermission(dev)
            item["activeFd"] = if (dev.deviceId == activeDeviceId) {
                activeConnection?.fileDescriptor
            } else {
                null
            }
            resultList.add(item)
        }
        return resultList
    }

    private fun openDevice(device: UsbDevice): Int {
        closeActiveConnection()
        val conn = usbManager.openDevice(device)
        activeConnection = conn
        activeDeviceId = if (conn != null) device.deviceId else null
        return conn?.fileDescriptor ?: -1
    }

    private fun closeActiveConnection() {
        activeConnection?.close()
        activeConnection = null
        activeDeviceId = null
    }

    override fun onDestroy() {
        super.onDestroy()
        runCatching { unregisterReceiver(usbReceiver) }
        closeActiveConnection()
    }
}