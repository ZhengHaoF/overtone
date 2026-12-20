package com.kugo.kugo.lan

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.net.wifi.WifiManager
import android.provider.Settings
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.IBinder
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.DataOutputStream
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.PI
import kotlin.math.sin

/**
 * 手机-车机 LAN 音频互联（docs/14）：音频通道 TCP 9528 服务端。
 *
 * 帧格式（大端，13 字节头）：
 *   magic u16 = 0xCA50 | type u8 (0x01 AUDIO / 0x02 FORMAT / 0x03 FLUSH / 0x04 EOS)
 *   specs u16 = bit15..12 采样率码(0:44.1k 1:48k 2:88.2k 3:96k) | bit11..8 位深(0:int16 1:float32)
 *               | bit7..4 声道 | bit3..0 保留
 *   ts u32 毫秒（曲目内位置）| len u32 | payload
 *
 * 控制通道（WS 9527）在 Dart 侧；WS 会话校验通过后 Dart 调 setSessionActive(true)
 * （必须在回 hello_ack 之前，避免车机抢先连 TCP 被拒），才允许 TCP 客户端接入。
 */
object LanAudioBus {
    const val TAG = "LanAudio"
    const val CHANNEL = "overtone/lan_audio"
    const val PORT = 9528

    @Volatile var service: LanAudioService? = null
    @Volatile var plugin: LanAudioPlugin? = null
    private val pending = CopyOnWriteArrayList<(LanAudioService) -> Unit>()

    fun withService(block: (LanAudioService) -> Unit) {
        val s = service
        if (s != null) block(s) else pending.add(block)
    }

    fun onServiceCreated(s: LanAudioService) {
        service = s
        pending.removeAll { p -> p(s); true }
    }

    fun onServiceDestroyed() { service = null }
}

class LanAudioPlugin private constructor(private val appContext: Context) {
    companion object {
        fun register(context: Context, messenger: BinaryMessenger) {
            if (LanAudioBus.plugin != null) return
            val plugin = LanAudioPlugin(context.applicationContext)
            LanAudioBus.plugin = plugin
            val channel = MethodChannel(messenger, LanAudioBus.CHANNEL)
            // 同一通道双向使用：Dart 侧 setMethodCallHandler 接收 native 推送。
            plugin.channel = channel
            channel.setMethodCallHandler { call, result ->
                plugin.handle(call, result)
            }
        }

        fun dispose() {
            LanAudioBus.plugin = null
        }
    }

    private val startedIntentLock = Any()
    internal var channel: MethodChannel? = null

    private fun serviceOr(start: Boolean): LanAudioService? {
        LanAudioBus.service?.let { return it }
        if (!start) return null
        val ctx = appContext
        val intent = Intent(ctx, LanAudioService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) ctx.startForegroundService(intent)
        else ctx.startService(intent)
        return null
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        // stopService 与电池优化入口不顺带把前台服务拉起来
        val svc = serviceOr(call.method != "stopService" && call.method != "requestIgnoreBatteryOptimizations")
        when (call.method) {
            "start" -> {
                if (svc != null) result.success(true)
                else result.success(true) // service 即将起，pending 命令随后执行
            }
            "getToken" -> {
                val sp = appContext.getSharedPreferences("lan_prefs", Context.MODE_PRIVATE)
                result.success(sp.getString("token", null))
            }
            "setToken" -> {
                val t = call.arguments as? String ?: ""
                appContext.getSharedPreferences("lan_prefs", Context.MODE_PRIVATE)
                    .edit().putString("token", t).apply()
                result.success(true)
            }
            // ---- v2 配对：serverId + 已配对车机列表 + 自动接受开关 ----
            "getServerId" -> {
                val sp = appContext.getSharedPreferences("lan_prefs", Context.MODE_PRIVATE)
                result.success(sp.getString("serverId", ""))
            }
            "setServerId" -> {
                val v = call.arguments as? String ?: ""
                appContext.getSharedPreferences("lan_prefs", Context.MODE_PRIVATE)
                    .edit().putString("serverId", v).apply()
                result.success(true)
            }
            "getPairs" -> {
                val sp = appContext.getSharedPreferences("lan_prefs", Context.MODE_PRIVATE)
                result.success(sp.getString("pairs", "{}"))
            }
            "setPairs" -> {
                val v = call.arguments as? String ?: "{}"
                appContext.getSharedPreferences("lan_prefs", Context.MODE_PRIVATE)
                    .edit().putString("pairs", v).apply()
                result.success(true)
            }
            "getAutoAccept" -> {
                val sp = appContext.getSharedPreferences("lan_prefs", Context.MODE_PRIVATE)
                result.success(sp.getBoolean("autoAccept", true))
            }
            "setAutoAccept" -> {
                val v = call.arguments as? Boolean ?: true
                appContext.getSharedPreferences("lan_prefs", Context.MODE_PRIVATE)
                    .edit().putBoolean("autoAccept", v).apply()
                result.success(true)
            }
            "getDeviceName" -> {
                result.success(android.os.Build.MODEL ?: "Android")
            }
            "setSessionActive" -> {
                val active = call.arguments as? Boolean ?: false
                LanAudioBus.withService { it.setSessionActive(active) }
                result.success(true)
            }
            "setPeerMaxChannels" -> {
                // WS 握手时按车机 caps 协商出的最大声道数，多声道源超出时手机端先降混
                val map = call.arguments as? Map<*, *>
                val ch = (map?.get("ch") as? Number)?.toInt() ?: 2
                LanAudioBus.withService { it.setPeerMaxCh(ch) }
                result.success(true)
            }
            "load" -> {
                val map = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                val source = map["source"] as? String ?: ""
                val headers = (map["headers"] as? Map<*, *>)
                    ?.mapKeys { it.key.toString() }?.mapValues { it.value.toString() }
                    ?: emptyMap()
                val play = map["play"] as? Boolean ?: true
                // Dart 传的曲目标识：EOS 回传时用它判断“这一条是不是当前曲目”
                val trackKey = map["trackKey"] as? String ?: ""
                if (source.isEmpty()) {
                    result.error("bad_args", "source empty", null)
                    return
                }
                LanAudioBus.withService { it.load(source, headers, play, trackKey) }
                result.success(true)
            }
            "play" -> { LanAudioBus.withService { it.play() }; result.success(true) }
            "pause" -> { LanAudioBus.withService { it.pause() }; result.success(true) }
            "stop" -> { LanAudioBus.withService { it.stopTrack() }; result.success(true) }
            "seek" -> {
                val ms = (call.arguments as? Number)?.toLong() ?: 0L
                LanAudioBus.withService { it.seek(ms) }
                result.success(true)
            }
            "testTone" -> {
                val map = call.arguments as? Map<*, *>
                val on = map?.get("on") as? Boolean ?: false
                val freq = (map?.get("freq") as? Number)?.toDouble() ?: 440.0
                LanAudioBus.withService { it.testTone(on, freq) }
                result.success(true)
            }
            "getState" -> {
                val s = svc
                result.success(mapOf(
                    "loaded" to (s?.loaded?.get() ?: false),
                    "playing" to (s?.isPlaying?.get() ?: false),
                    "positionMs" to (s?.positionMs?.get() ?: 0L),
                    "durationMs" to (s?.durationMs?.get() ?: 0L),
                    "clientConnected" to (s?.clientConnected?.get() ?: false),
                ))
            }
            "requestIgnoreBatteryOptimizations" -> {
                result.success(requestIgnoreBatteryOptimizations())
            }
            "stopService" -> {
                appContext.stopService(Intent(appContext, LanAudioService::class.java))
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    /**
     * 打开系统电池优化豁免申请页（国产 ROM 后台冻结进程的引导入口）。
     * 先试 ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS（带 package: uri 直达弹窗），
     * 失败回退 ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS 设置列表；均失败只打 Log 返回 false。
     */
    private fun requestIgnoreBatteryOptimizations(): Boolean {
        val intents = listOf(
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:${appContext.packageName}")
            },
            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
        )
        for (intent in intents) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                appContext.startActivity(intent)
                return true
            } catch (e: Exception) {
                Log.w(LanAudioBus.TAG, "[lan-audio] open battery optimization settings failed: ${e.message}")
            }
        }
        return false
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    internal fun notify(method: String, arg: Any?) {
        // MethodChannel 必须在主线程调用
        mainHandler.post {
            try {
                channel?.invokeMethod(method, arg)
            } catch (e: Exception) {
                Log.w(LanAudioBus.TAG, "[lan-audio] notify $method failed: ${e.message}")
            }
        }
    }
}

class LanAudioService : Service() {
    companion object {
        const val TYPE_AUDIO = 0x01
        const val TYPE_FORMAT = 0x02
        const val TYPE_FLUSH = 0x03
        const val TYPE_EOS = 0x04

        fun sampleRateCode(sr: Int): Int = when (sr) {
            44100 -> 0; 48000 -> 1; 88200 -> 2; 96000 -> 3; else -> 1
        }

        fun specs(sr: Int, float32: Boolean, channels: Int): Int =
            (sampleRateCode(sr) shl 12) or ((if (float32) 1 else 0) shl 8) or ((channels and 0xF) shl 4)
    }

    private val lock = Any()
    private var serverThread: Thread? = null
    private var server: ServerSocket? = null
    private var client: Socket? = null
    private var out: DataOutputStream? = null

    // 会话有效性（WS 校验通过后由 Dart 打开）
    private val sessionActive = AtomicBoolean(false)

    /**
     * 会话期间持一把 PARTIAL_WAKE_LOCK：手机暂停播放又切后台时，系统本来没有音频在跑，
     * CPU 一睡，Dart 的心跳定时器和 9527 监听都会哑掉，车机就判掉线。持锁能把这段
     * 「不该睡」的时间撑住（厂商的「后台冻结」仍需用户在系统里加白名单）。
     */
    private var sessionWakeLock: android.os.PowerManager.WakeLock? = null

    /**
     * 与 WakeLock 并行的会话期 WifiLock：只持 CPU 锁时息屏后 Wi-Fi 省电仍会让射频深度休眠、
     * 局域网包被丢，心跳/音频就断。会话期间以 FULL_LOW_LATENCY 阻止 Wi-Fi 休眠。
     */
    private var sessionWifiLock: WifiManager.WifiLock? = null

    // 对 Dart 暴露的状态
    val loaded = AtomicBoolean(false)
    val isPlaying = AtomicBoolean(false)
    /** “应该出声”的用户意图：车机掉线时 isPlaying 会停，但它保留，重连据此续播。 */
    private val desiredPlaying = AtomicBoolean(false)
    val positionMs = AtomicLong(0L)
    val durationMs = AtomicLong(0L)
    /** Dart 在当前 load 里传下来的曲目标识，EOS 时原样回传，供 Dart 判断这条是不是当前曲目。 */
    private val loadedKey = java.util.concurrent.atomic.AtomicReference("")
    val clientConnected = AtomicBoolean(false)

    // 解码器状态（仅 cmdHandler 线程访问；decodeLoop 除外）
    private var extractor: MediaExtractor? = null
    private var codec: MediaCodec? = null
    private var decodeThread: Thread? = null
    private var decodeCancel: AtomicBoolean? = null
    private var sawFormat = false
    private var outSr = 48000
    private var outCh = 2
    private var outFloat = false
    /** audio/raw 直通：输出编码=输入轨编码，输出格式里的 KEY_PCM_ENCODING 会谎报请求值。 */
    private var rawPassthrough = false
    private var rawPassthroughFloat = false
    /** 实际写进 specs/发出去的声道数：min(解码输出, 车机能力)，超出时降混。 */
    private var sendCh = 2
    /** 车机可渲染最大声道数（WS 握手时 Dart 按 caps 协商下发），缺省 2 只认立体声。 */
    @Volatile private var peerMaxCh = 2
    @Volatile private var pendingSeekMs = -1L

    // 测试音源
    @Volatile private var toneOn = false
    @Volatile private var toneFreq = 440.0

    private var cmdThread: HandlerThread? = null
    private var cmdHandler: Handler? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        LanAudioBus.onServiceCreated(this)
        startForegroundCompat()
        cmdThread = HandlerThread("lan-audio-cmd").also { it.start() }
        cmdHandler = Handler(cmdThread!!.looper)
        startServer()
        Log.i(LanAudioBus.TAG, "[lan-audio] service created")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

    override fun onDestroy() {
        LanAudioBus.onServiceDestroyed()
        sessionActive.set(false)
        releaseSessionWakeLock()
        releaseSessionWifiLock()
        stopDecodeInternal()
        closeClient()
        try { server?.close() } catch (_: Exception) {}
        cmdThread?.quitSafely()
        cmdThread = null
        cmdHandler = null
        Log.i(LanAudioBus.TAG, "[lan-audio] service destroyed")
        super.onDestroy()
    }

    private fun startForegroundCompat() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val pi = packageManager.getLaunchIntentForPackage(packageName)
        val pFlag = PendingIntent.getActivity(this, 0, pi, PendingIntent.FLAG_IMMUTABLE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel("lan_audio", "车机互联", NotificationManager.IMPORTANCE_LOW)
            nm.createNotificationChannel(ch)
            val n = Notification.Builder(this, "lan_audio")
                .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
                .setContentTitle("车机互联音频服务")
                .setContentIntent(pFlag)
                .setOngoing(true)
                .build()
            startForeground(1, n)
        } else {
            @Suppress("DEPRECATION")
            val n = Notification.Builder(this)
                .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
                .setContentTitle("车机互联音频服务")
                .setContentIntent(pFlag)
                .setOngoing(true)
                .build()
            startForeground(1, n)
        }
    }

    // ---- TCP 服务端 ----

    private fun startServer() {
        serverThread = Thread {
            try {
                server = ServerSocket(LanAudioBus.PORT)
                Log.i(LanAudioBus.TAG, "[lan-audio] tcp server listening on ${LanAudioBus.PORT}")
                while (!Thread.currentThread().isInterrupted) {
                    val s = try { server!!.accept() } catch (_: Exception) { break }
                    if (!sessionActive.get()) {
                        Log.w(LanAudioBus.TAG, "[lan-audio] reject client ${s.inetAddress} (session not active)")
                        try { s.close() } catch (_: Exception) {}
                        continue
                    }
                    synchronized(lock) {
                        closeClientLocked()
                        client = s
                        s.tcpNoDelay = true
                        out = DataOutputStream(s.getOutputStream().buffered())
                        clientConnected.set(true)
                    }
                    Log.i(LanAudioBus.TAG, "[lan-audio] car client connected ${s.inetAddress}")
                    // 新客户端接入后恢复推流（测试音或已加载曲目），否则首帧失败
                    // 的退出会让 loop 永久死掉
                    cmdHandler?.post {
                        // FORMAT 只在解码首帧发一次；中途接入的客户端收不到，
                        // 重发缓存的 specs 让其重建管线（之后才能收 AUDIO 帧）
                        if (sawFormat && loaded.get() && !toneOn) {
                            sendFrame(TYPE_FORMAT, positionMs.get(), ByteArray(0), specs(outSr, outFloat, outCh))
                        }
                        when {
                            toneOn -> startPush()
                            // 断线前在播：从冻结的断点继续（codec/extractor 未释放）
                            desiredPlaying.get() && loaded.get() -> {
                                isPlaying.set(true)
                                startPush()
                                Log.i(LanAudioBus.TAG,
                                    "[lan-audio] client reconnected, resume from ${positionMs.get()}ms")
                                LanAudioBus.plugin?.notify("car_back", positionMs.get())
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                Log.e(LanAudioBus.TAG, "[lan-audio] tcp server error", e)
            }
        }.also { it.start() }
    }

    private fun closeClientLocked() {
        try { client?.close() } catch (_: Exception) {}
        client = null
        out = null
        clientConnected.set(false)
    }

    private fun closeClient() = synchronized(lock) { closeClientLocked() }

    // ---- Dart 控制入口（cmdHandler 线程串行化）----

    private fun onHandler(block: () -> Unit) {
        cmdHandler?.post(block) ?: block()
    }

    fun setSessionActive(active: Boolean) {
        sessionActive.set(active)
        Log.i(LanAudioBus.TAG, "[lan-audio] sessionActive=$active")
        if (active) {
            acquireSessionWakeLock()
            acquireSessionWifiLock()
        } else {
            releaseSessionWakeLock()
            releaseSessionWifiLock()
            // 车机没了就停，不再按墙钟空放整首歌；解码位置/解码器保留，重连续播
            freezeForClientLoss(notifyDart = false)
            closeClient()
        }
    }

    /** 车机可渲染最大声道数（WS 握手时 Dart 按 caps 协商下发），多声道源超出时先降混。 */
    fun setPeerMaxCh(ch: Int) {
        peerMaxCh = ch.coerceIn(1, 8)
        Log.i(LanAudioBus.TAG, "[lan-audio] peer maxCh=$peerMaxCh")
    }

    private fun acquireSessionWakeLock() {
        if (sessionWakeLock?.isHeld == true) return
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
            sessionWakeLock = pm.newWakeLock(
                android.os.PowerManager.PARTIAL_WAKE_LOCK,
                "overtone:lan-session",
            ).apply {
                setReferenceCounted(false)
                acquire()
            }
            Log.i(LanAudioBus.TAG, "[lan-audio] session wakelock acquired")
        } catch (e: Exception) {
            Log.w(LanAudioBus.TAG, "[lan-audio] acquire wakelock failed: ${e.message}")
        }
    }

    @Suppress("DEPRECATION")
    private fun acquireSessionWifiLock() {
        if (sessionWifiLock?.isHeld == true) return
        try {
            val wm = getSystemService(Context.WIFI_SERVICE) as WifiManager
            // Q+ 用低延迟模式（省电且不抬高射频功耗），低版本回退 HIGH_PERF；常量本身已弃用故 suppress
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                WifiManager.WIFI_MODE_FULL_LOW_LATENCY
            } else {
                WifiManager.WIFI_MODE_FULL_HIGH_PERF
            }
            sessionWifiLock = wm.createWifiLock(mode, "overtone:lan-session-wifi").apply {
                setReferenceCounted(false)
                acquire()
            }
            Log.i(LanAudioBus.TAG, "[lan-audio] session wifi lock acquired")
        } catch (e: Exception) {
            Log.w(LanAudioBus.TAG, "[lan-audio] acquire wifi lock failed: ${e.message}")
        }
    }

    private fun releaseSessionWifiLock() {
        try {
            sessionWifiLock?.let { if (it.isHeld) it.release() }
        } catch (e: Exception) {
            Log.w(LanAudioBus.TAG, "[lan-audio] release wifi lock failed: ${e.message}")
        }
        sessionWifiLock = null
    }

    private fun releaseSessionWakeLock() {
        try {
            sessionWakeLock?.let { if (it.isHeld) it.release() }
        } catch (e: Exception) {
            Log.w(LanAudioBus.TAG, "[lan-audio] release wakelock failed: ${e.message}")
        }
        sessionWakeLock = null
    }

    /**
     * 车机断开（WS 掉线或音频 socket 写失败）：把 isPlaying 落下、停在当前样本。
     * 不释放 codec/extractor、不 seek，重连时 startPush 会从断点继续。
     * [notifyDart] 用于 native 先发现掉线的场景（无线闪断没有 FIN），让 Dart 也暂停 UI。
     */
    private fun freezeForClientLoss(notifyDart: Boolean) {
        if (!isPlaying.getAndSet(false)) return
        desiredPlaying.set(true)
        Log.i(LanAudioBus.TAG, "[lan-audio] client lost, frozen at ${positionMs.get()}ms")
        if (notifyDart) LanAudioBus.plugin?.notify("car_lost", positionMs.get())
    }

    fun load(
        source: String,
        headers: Map<String, String>,
        play: Boolean,
        trackKey: String = "",
    ) {
        onHandler {
            loadedKey.set(trackKey)
            startDecode(source, headers, play)
        }
    }

    fun play() {
        onHandler {
            if (loaded.get()) {
                desiredPlaying.set(true)
                isPlaying.set(true)
                startPush()
            }
        }
    }

    fun pause() {
        onHandler {
            desiredPlaying.set(false)
            if (isPlaying.getAndSet(false)) {
                sendFrame(TYPE_FLUSH, positionMs.get(), ByteArray(0))
                Log.i(LanAudioBus.TAG, "[lan-audio] paused, flush sent")
            }
        }
    }

    fun stopTrack() {
        onHandler {
            desiredPlaying.set(false)
            sendFrame(TYPE_EOS, positionMs.get(), ByteArray(0))
            stopDecodeInternal()
        }
    }

    fun seek(ms: Long) {
        pendingSeekMs = ms
        positionMs.set(ms)
        Log.i(LanAudioBus.TAG, "[lan-audio] pending seek $ms")
    }

    fun testTone(on: Boolean, freq: Double) {
        onHandler {
            toneOn = on
            toneFreq = freq
            desiredPlaying.set(false)
            if (on) {
                stopDecodeInternal()
                startPush()
                Log.i(LanAudioBus.TAG, "[lan-audio] test tone on freq=$freq")
            } else {
                if (isPlaying.getAndSet(false)) {
                    sendFrame(TYPE_FLUSH, positionMs.get(), ByteArray(0))
                }
                Log.i(LanAudioBus.TAG, "[lan-audio] test tone off")
            }
        }
    }

    // ---- 解码与推流 ----

    private fun startDecode(source: String, headers: Map<String, String>, play: Boolean) {
        val hadLoaded = loaded.get()
        stopDecodeInternal()
        if (hadLoaded) {
            // 切歌时立即冲刷车机端残留缓冲，避免上一首尾音延迟下一首 FORMAT
            sendFrame(TYPE_FLUSH, 0L, ByteArray(0))
        }
        positionMs.set(0L)
        desiredPlaying.set(play)
        try {
            val ex = MediaExtractor()
            if (source.startsWith("/")) {
                // scoped storage 下路径直开不可靠，走 fd（app 自己目录内可读）
                java.io.FileInputStream(java.io.File(source)).use { fis ->
                    ex.setDataSource(fis.fd)
                }
            } else {
                ex.setDataSource(this, Uri.parse(source), headers)
            }
            var trackIdx = -1
            var fmt: MediaFormat? = null
            for (i in 0 until ex.trackCount) {
                val f = ex.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) { trackIdx = i; fmt = f; break }
            }
            if (trackIdx < 0 || fmt == null) {
                ex.release()
                throw IllegalStateException("no audio track")
            }
            ex.selectTrack(trackIdx)
            val mime = fmt.getString(MediaFormat.KEY_MIME)!!
            val cd = MediaCodec.createDecoderByType(mime)
            rawPassthrough = mime == "audio/raw"
            rawPassthroughFloat = rawPassthrough &&
                fmt.getInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_16BIT) ==
                AudioFormat.ENCODING_PCM_FLOAT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !rawPassthrough) {
                // 请求 float 输出以无损承接 24bit 源；解码器不支持时会回落 int16。
                // audio/raw 不请求：OMX raw decoder 是纯透传，请求 float 只会让输出格式谎报。
                fmt.setInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_FLOAT)
            }
            cd.configure(fmt, null, null, 0)
            cd.start()
            extractor = ex
            codec = cd
            loaded.set(true)
            val dur = if (fmt.containsKey(MediaFormat.KEY_DURATION))
                fmt.getLong(MediaFormat.KEY_DURATION) / 1000 else 0L
            durationMs.set(dur)
            sawFormat = false
            pendingSeekMs = -1L
            LanAudioBus.plugin?.notify("duration", dur)
            Log.i(LanAudioBus.TAG, "[lan-audio] loaded src=$source dur=${dur}ms mime=$mime")
            if (play) startPush()
        } catch (e: Exception) {
            Log.e(LanAudioBus.TAG, "[lan-audio] load failed: $source", e)
            stopDecodeInternal()
            LanAudioBus.plugin?.notify("error", "load failed: ${e.message}")
        }
    }

    private fun stopDecodeInternal() {
        val cancel = decodeCancel
        decodeCancel = null
        cancel?.set(true)
        val t = decodeThread
        decodeThread = null
        t?.interrupt()
        if (t != null && t !== Thread.currentThread()) {
            try { t.join(500) } catch (_: InterruptedException) {}
        }
        val cd = codec
        val ex = extractor
        codec = null
        extractor = null
        // 仅当旧线程已退出时由本线程释放；若旧线程仍在原生 readSampleData 中阻塞，
        // 交由其自身的 finally 块在返回后安全释放，避免并发 release 崩溃。
        if (t == null || !t.isAlive) {
            try { cd?.stop() } catch (_: Exception) {}
            try { cd?.release() } catch (_: Exception) {}
            try { ex?.release() } catch (_: Exception) {}
        }
        loaded.set(false)
        isPlaying.set(false)
        sawFormat = false
        pendingSeekMs = -1L
    }

    private fun startPush() {
        if (decodeThread?.isAlive == true) return
        val cancel = AtomicBoolean(false)
        decodeCancel = cancel
        if (toneOn) {
            isPlaying.set(true)
            decodeThread = Thread({ toneLoop(cancel) }, "lan-tone").also { it.start() }
            return
        }
        val cd = codec ?: return
        val ex = extractor ?: return
        isPlaying.set(true)
        decodeThread = Thread({ decodeLoop(cd, ex, cancel) }, "lan-decode").also { it.start() }
    }

    private fun sleepCancelable(ms: Long, cancel: AtomicBoolean) {
        if (ms <= 0 || cancel.get()) return
        try {
            Thread.sleep(ms)
        } catch (_: InterruptedException) {
            // 切歌/停止时立即唤醒
        }
    }

    /** 正弦测试源：44.1k / 16bit / 立体声，20ms 一帧，允许超前 ~120ms 抗转发抖动。 */
    private fun toneLoop(cancel: AtomicBoolean) {
        val sr = 44100
        val ch = 2
        val frameMs = 20L
        val samplesPerFrame = (sr * frameMs / 1000).toInt() // 882
        val buf = ByteArray(samplesPerFrame * ch * 2)
        var phase = 0.0
        var ts = positionMs.get()
        var baseTs = -1L
        var baseWall = 0L
        sendFrame(TYPE_FORMAT, 0L, ByteArray(0), specs(sr, false, ch))
        var lastNotify = System.nanoTime()
        while (!Thread.currentThread().isInterrupted && !cancel.get() && toneOn) {
            val step = 2 * PI * toneFreq / sr
            var bi = 0
            for (i in 0 until samplesPerFrame) {
                val v = (sin(phase) * 12000).toInt()
                phase += step
                // little-endian int16 × 2 声道
                buf[bi++] = (v and 0xFF).toByte()
                buf[bi++] = ((v shr 8) and 0xFF).toByte()
                buf[bi++] = (v and 0xFF).toByte()
                buf[bi++] = ((v shr 8) and 0xFF).toByte()
            }
            if (!sendFrame(TYPE_AUDIO, ts, buf)) break
            if (baseTs < 0) {
                baseTs = ts
                baseWall = SystemClock.elapsedRealtime()
            }
            ts += frameMs
            positionMs.set(ts)
            if (System.nanoTime() - lastNotify > 500_000_000) {
                lastNotify = System.nanoTime()
                LanAudioBus.plugin?.notify("position", ts)
            }
            // 领先超过 120ms 才等待；落后时立即追帧（adb forward / Wi-Fi 抖动吸收）
            val aheadMs = (ts - baseTs) - (SystemClock.elapsedRealtime() - baseWall)
            if (aheadMs > 120) sleepCancelable(aheadMs - 120, cancel)
        }
    }

    private fun decodeLoop(cd: MediaCodec, ex: MediaExtractor, cancel: AtomicBoolean) {
        // 等 TCP 客户端就绪：cmd.load_media 触发后车机重连需要数秒
        //（watchdog 退避 + forward 桥接），解码若不等客户端帧会全部丢失
        var waited = 0
        while (!clientConnected.get() && waited < 15_000 && !cancel.get() && !Thread.currentThread().isInterrupted) {
            sleepCancelable(100, cancel)
            waited += 100
        }
        if (cancel.get() || Thread.currentThread().isInterrupted) {
            releaseIfOwned(cd, ex)
            return
        }
        if (!clientConnected.get()) {
            Log.w(LanAudioBus.TAG, "[lan-audio] no client after 15s, decode aborted")
            isPlaying.set(false)
            return
        }
        Log.i(LanAudioBus.TAG, "[lan-audio] client ready after ${waited}ms, start decode push")
        val info = MediaCodec.BufferInfo()
        var inputDone = false
        var basePtsUs = -1L
        var baseWallNs = 0L
        var lastNotify = System.nanoTime()
        try {
            while (!Thread.currentThread().isInterrupted && !cancel.get()) {
                // seek 串行化：由本线程执行，避免与 dequeue 并发 flush
                val sk = pendingSeekMs
                if (sk >= 0) {
                    pendingSeekMs = -1L
                    sendFrame(TYPE_FLUSH, sk, ByteArray(0))
                    cd.flush()
                    ex.seekTo(sk * 1000, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                    inputDone = false
                    basePtsUs = -1L
                    positionMs.set(sk)
                    LanAudioBus.plugin?.notify("position", sk)
                    Log.i(LanAudioBus.TAG, "[lan-audio] seek applied to $sk")
                }
                if (!isPlaying.get() || cancel.get()) break
                if (!inputDone) {
                    val inIdx = cd.dequeueInputBuffer(10_000)
                    if (inIdx >= 0) {
                        val ib = cd.getInputBuffer(inIdx)!!
                        val size = ex.readSampleData(ib, 0)
                        if (size < 0) {
                            cd.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            cd.queueInputBuffer(inIdx, 0, size, ex.sampleTime, 0)
                            ex.advance()
                        }
                    }
                }
                if (cancel.get()) break
                val outIdx = cd.dequeueOutputBuffer(info, 10_000)
                when {
                    outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val of = cd.outputFormat
                        outSr = of.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        outCh = of.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        outFloat = if (rawPassthrough) rawPassthroughFloat else
                            Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
                            of.getInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_16BIT) ==
                            AudioFormat.ENCODING_PCM_FLOAT
                        sendCh = if (outCh > peerMaxCh) 2 else outCh
                        sawFormat = true
                        sendFrame(TYPE_FORMAT, positionMs.get(), ByteArray(0), specs(outSr, outFloat, sendCh))
                        Log.i(LanAudioBus.TAG,
                            if (sendCh == outCh) "[lan-audio] format sr=$outSr ch=$outCh float=$outFloat"
                            else "[lan-audio] format sr=$outSr ch=$outCh → downmix→$sendCh (peer max $peerMaxCh) float=$outFloat")
                    }
                    outIdx >= 0 -> {
                        if (!cancel.get() && info.size > 0 && (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) == 0) {
                            val ob = cd.getOutputBuffer(outIdx)!!
                            ob.position(info.offset)
                            ob.limit(info.offset + info.size)
                            if (!sawFormat) {
                                val of = cd.outputFormat
                                outSr = of.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                                outCh = of.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                                sendCh = if (outCh > peerMaxCh) 2 else outCh
                                outFloat = if (rawPassthrough) rawPassthroughFloat else
                                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
                                    of.getInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_16BIT) ==
                                    AudioFormat.ENCODING_PCM_FLOAT
                                sawFormat = true
                                sendFrame(TYPE_FORMAT, positionMs.get(), ByteArray(0), specs(outSr, outFloat, sendCh))
                                Log.i(LanAudioBus.TAG,
                                    if (sendCh == outCh) "[lan-audio] format(fallback) sr=$outSr ch=$outCh float=$outFloat"
                                    else "[lan-audio] format(fallback) sr=$outSr ch=$outCh → downmix→$sendCh (peer max $peerMaxCh) float=$outFloat")
                            }
                            if (basePtsUs < 0) {
                                basePtsUs = info.presentationTimeUs
                                baseWallNs = System.nanoTime()
                            }
                            // 按 pts 节拍推送，允许超前 ~150ms 填充车机侧抖动缓冲
                            val ptsAheadMs = (info.presentationTimeUs - basePtsUs) / 1000 -
                                (System.nanoTime() - baseWallNs) / 1_000_000
                            if (ptsAheadMs > 150) sleepCancelable(ptsAheadMs - 150, cancel)
                            if (!cancel.get() && isPlaying.get()) {
                                val frame = ByteArray(info.size)
                                ob.get(frame)
                                // 车机声道能力不足时先降混再推（样本数守恒，pts 不变）
                                val payload = if (sendCh != outCh) downmixToStereo(frame, frame.size, outCh, outFloat) else frame
                                sendFrame(TYPE_AUDIO, info.presentationTimeUs / 1000, payload)
                                positionMs.set(info.presentationTimeUs / 1000)
                                if (System.nanoTime() - lastNotify > 500_000_000) {
                                    lastNotify = System.nanoTime()
                                    LanAudioBus.plugin?.notify("position", positionMs.get())
                                }
                            }
                        }
                        cd.releaseOutputBuffer(outIdx, false)
                        if (!cancel.get() && (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            sendFrame(TYPE_EOS, positionMs.get(), ByteArray(0))
                            isPlaying.set(false)
                            desiredPlaying.set(false)
                            // 带上曲目标识：Dart 侧据此丢弃“旧曲目播完”的迟到 EOS
                            LanAudioBus.plugin?.notify("completed", loadedKey.get())
                            Log.i(LanAudioBus.TAG, "[lan-audio] eos at ${positionMs.get()}ms")
                            break
                        }
                    }
                }
            }
        } catch (e: Exception) {
            if (!cancel.get()) {
                Log.e(LanAudioBus.TAG, "[lan-audio] decode loop error", e)
                isPlaying.set(false)
                LanAudioBus.plugin?.notify("error", "decode: ${e.message}")
            }
        } finally {
            // 若已被 stopDecodeInternal 放弃所有权（例如阻塞在 readSampleData 超时），由本线程兜底释放
            if (cancel.get()) {
                releaseIfOwned(cd, ex)
            }
        }
    }

    private fun releaseIfOwned(cd: MediaCodec, ex: MediaExtractor) {
        if (codec === cd || extractor === ex) return
        try { cd.stop() } catch (_: Exception) {}
        try { cd.release() } catch (_: Exception) {}
        try { ex.release() } catch (_: Exception) {}
    }

    // ---- 帧写出 ----

    private fun sendFrame(type: Int, ts: Long, payload: ByteArray, specsOverride: Int = -1): Boolean {
        // 没有音频客户端（车机连上了控制通道但 9528 不通）时也要冻结，否则解码照样按墙钟往前跑，
        // 等音频真正连上时接到的就是一条跑掉的的时间轴。FLUSH/EOS 这类收尾帧不触发，避免把用户主动暂停当成掉线。
        val o = out ?: run {
            if (type == TYPE_AUDIO || type == TYPE_FORMAT) freezeForClientLoss(notifyDart = sessionActive.get())
            return false
        }
        synchronized(lock) {
            try {
                o.writeShort(0xCA50)
                o.writeByte(type)
                // 解码输出声道数与实际发送声道数（降混后）分高：FORMAT/AUDIO 的 specs
                // 必须写发送值，否则车机会按错声道数建轨/解析交错数据
                o.writeShort(if (specsOverride >= 0) specsOverride else specs(outSr, outFloat, sendCh))
                o.writeInt(ts.toInt())
                o.writeInt(payload.size)
                o.write(payload)
                o.flush()
                return true
            } catch (e: Exception) {
                Log.w(LanAudioBus.TAG, "[lan-audio] send frame failed: ${e.message}")
                closeClientLocked()
                // native 先发现掉线（无线闪断/车机断电没有 FIN）：立刻冻结并通知 Dart
                freezeForClientLoss(notifyDart = sessionActive.get())
                return false
            }
        }
    }

    /**
     * 交错多声道 PCM → 立体声（ITU-R BS.775 权重，LFE 丢弃）。
     * 解码器输出顺序（WAVE/FFmpeg 约定，与 Android AudioFormat.CHANNEL_OUT_5POINT1/7POINT1
     * 的定义一致）：5.1 = FL FR FC LFE BL BR；7.1 = FL FR FC LFE BL BR SL SR。
     * 返回降混后的新数组（长度 = frames×2×bytesPer）；inCh 不足 3 时原样返回不拷贝。
     */
    fun downmixToStereo(src: ByteArray, size: Int, inCh: Int, float: Boolean): ByteArray {
        if (inCh <= 2 || size <= 0) return src
        val bytesPer = if (float) 4 else 2
        val frames = size / (inCh * bytesPer)
        if (frames <= 0) return src
        val dst = ByteArray(frames * 2 * bytesPer)
        var si = 0
        if (float) {
            val fb = java.nio.ByteBuffer.wrap(src).order(java.nio.ByteOrder.LITTLE_ENDIAN).asFloatBuffer()
            val db = java.nio.ByteBuffer.wrap(dst).order(java.nio.ByteOrder.LITTLE_ENDIAN)
            for (i in 0 until frames) {
                val base = si / 4
                val fl = fb.get(base)
                val fr = fb.get(base + 1)
                val fc = if (inCh >= 6) fb.get(base + 2) else 0f
                // 5.1: BL=idx4 BR=idx5；7.1: 再加 SL=idx6 SR=idx7（LFE=idx3 丢弃）
                val bl = fb.get(base + 4)
                val br = fb.get(base + 5)
                val sl = if (inCh >= 8) fb.get(base + 6) else 0f
                val sr = if (inCh >= 8) fb.get(base + 7) else 0f
                val k = 0.707f
                var l = fl + k * fc + k * bl + k * sl
                var r = fr + k * fc + k * br + k * sr
                if (l > 1f) l = 1f else if (l < -1f) l = -1f
                if (r > 1f) r = 1f else if (r < -1f) r = -1f
                db.putFloat(l); db.putFloat(r)
                si += inCh * 4
            }
        } else {
            val sb = java.nio.ByteBuffer.wrap(src).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            val db = java.nio.ByteBuffer.wrap(dst).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            for (i in 0 until frames) {
                val base = si / 2
                val fl = sb.get(base)
                val fr = sb.get(base + 1)
                val fc = if (inCh >= 6) sb.get(base + 2) else 0
                val bl = sb.get(base + 4)
                val br = sb.get(base + 5)
                val sl = if (inCh >= 8) sb.get(base + 6) else 0
                val sr = if (inCh >= 8) sb.get(base + 7) else 0
                val k = 0.707f
                // int32 累加再 clamp 回 int16
                var l = fl + (k * fc).toInt() + (k * bl).toInt() + (k * sl).toInt()
                var r = fr + (k * fc).toInt() + (k * br).toInt() + (k * sr).toInt()
                if (l > 32767) l = 32767 else if (l < -32768) l = -32768
                if (r > 32767) r = 32767 else if (r < -32768) r = -32768
                db.put(l.toShort()); db.put(r.toShort())
                si += inCh * 2
            }
        }
        return dst
    }
}
