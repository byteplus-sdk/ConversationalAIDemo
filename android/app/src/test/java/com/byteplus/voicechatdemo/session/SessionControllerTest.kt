package com.byteplus.voicechatdemo.session

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import com.byteplus.voicechatdemo.config.AppSettings
import io.mockk.*
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder

class SessionControllerTest {
    private lateinit var controller: SessionController
    private lateinit var callbacks: SessionController.Callbacks

    @Before fun setUp() {
        mockkStatic(Looper::class, SystemClock::class, Log::class)
        every { Log.d(any(), any()) } returns 0
        every { Log.e(any(), any()) } returns 0
        mockkConstructor(Handler::class)
        every { Looper.getMainLooper() } returns mockk()
        every { SystemClock.elapsedRealtime() } returns 1000L
        every { anyConstructed<Handler>().removeCallbacks(any()) } just Runs
        every { anyConstructed<Handler>().postDelayed(any(), any()) } returns true
        val activity = mockk<Activity>()
        every { activity.getSystemService(Context.AUDIO_SERVICE) } returns null
        every { activity.runOnUiThread(any()) } answers { firstArg<Runnable>().run() }
        callbacks = mockk(relaxUnitFun = true)
        every { callbacks.settings } returns AppSettings()
        every { callbacks.hasSubtitleHistory } returns true
        controller = SessionController(activity, callbacks)
    }

    @After fun tearDown() {
        controller.destroy()
        unmockkAll()
    }

    private fun set(name: String, value: Any?) {
        SessionController::class.java.getDeclaredField(name).apply { isAccessible = true }.set(controller, value)
    }

    // Exercise the existing private parser without exposing a production-only test API.
    private fun invoke(name: String, vararg args: Any?): Any? =
        SessionController::class.java.declaredMethods.single { it.name == name }
            .apply { isAccessible = true }.invoke(controller, *args)

    private fun frame(magic: Int, payload: String): ByteBuffer {
        val bytes = payload.toByteArray(Charsets.UTF_8)
        return ByteBuffer.allocate(8 + bytes.size).order(ByteOrder.BIG_ENDIAN)
            .putInt(magic).putInt(bytes.size).put(bytes).apply { flip() }
    }

    @Test fun testIsAgentUser_RecognizesOnlyAgentIdentifiers_BitsUT() {
        assertTrue(controller.isAgentUser("RobotMan_"))
        assertTrue(controller.isAgentUser("voiceChat-test"))
        for (id in listOf(null, "", "user", "RobotMan_other", "VoiceChat-test")) assertFalse(controller.isAgentUser(id))
    }

    @Test fun testParseBinaryMessage_UsesBigEndianAndPreservesBufferPosition_BitsUT() {
        val input = frame(0x636F6E76, "{\"TaskId\":\"test-task\"}").order(ByteOrder.LITTLE_ENDIAN)
        val result = invoke("parseBinaryMessage", input, 0x636F6E76) as JSONObject
        assertEquals("test-task", result.getString("TaskId"))
        assertEquals(0, input.position())
        assertEquals(ByteOrder.LITTLE_ENDIAN, input.order())
    }

    @Test fun testParseBinaryMessage_RejectsMalformedFrames_BitsUT() {
        val invalid = listOf(null, ByteBuffer.allocate(7), frame(123, "{}"),
            ByteBuffer.allocate(8).putInt(0x636F6E76).putInt(0).apply { flip() },
            ByteBuffer.allocate(9).putInt(0x636F6E76).putInt(2).put(1).apply { flip() },
            frame(0x636F6E76, "x".repeat(16385)), frame(0x636F6E76, "not-json"))
        for (input in invalid) assertNull(invoke("parseBinaryMessage", input, 0x636F6E76))
    }

    @Test fun testParseSubtitles_ExtractsDataOnlyFromSubtitleFrames_BitsUT() {
        val result = invoke("parseSubtitles", frame(0x73756276, "{\"data\":[{\"text\":\"hello\"}]}")) as JSONArray
        assertEquals("hello", result.getJSONObject(0).getString("text"))
        assertNull(invoke("parseSubtitles", frame(0x636F6E76, "{\"data\":[]}")))
        assertNull(invoke("parseSubtitles", frame(0x73756276, "{}")))
    }

    @Test fun testOnRoomBinaryMessageReceived_FiltersStaleGenerationAndTask_BitsUT() {
        set("calling", true); set("generation", 2); set("agentJoined", true); set("agentStartConfirmed", true)
        set("callSession", JSONObject().put("taskId", "test-task"))
        val message = frame(0x636F6E76, "{\"TaskId\":\"test-task\",\"Stage\":{\"Code\":3}}")
        invoke("onRoomBinaryMessageReceived", message, 1)
        assertEquals(-1, controller.agentStage)
        invoke("onRoomBinaryMessageReceived", frame(0x636F6E76, "{\"TaskId\":\"other\",\"Stage\":{\"Code\":3}}"), 2)
        assertEquals(-1, controller.agentStage)
        invoke("onRoomBinaryMessageReceived", message, 2)
        assertEquals(3, controller.agentStage)
        verify(exactly = 1) { callbacks.setAgentState(3) }
    }

    @Test fun testOnRoomBinaryMessageReceived_SubtitlesRequireActiveCurrentCall_BitsUT() {
        set("calling", true); set("generation", 2)
        val message = frame(0x73756276, "{\"data\":[{\"text\":\"hello\"},7]}")
        invoke("onRoomBinaryMessageReceived", message, 1)
        verify(exactly = 0) { callbacks.addSubtitle(any()) }
        invoke("onRoomBinaryMessageReceived", message, 2)
        verify(exactly = 1) { callbacks.addSubtitle(match { it!!.getString("text") == "hello" }) }
        every { callbacks.hasSubtitleHistory } returns false
        invoke("onRoomBinaryMessageReceived", message, 2)
        set("calling", false)
        invoke("onRoomBinaryMessageReceived", message, 2)
        verify(exactly = 1) { callbacks.addSubtitle(any()) }
    }

    @Test fun testUpdateTrialCountdown_RoundsUpAndSchedulesRemainingInterval_BitsUT() {
        set("calling", true); set("callDeadlineMs", 1001L)
        controller.updateTrialCountdown()
        verify { callbacks.setTrialCountdown("Free trial duration: 00:01") }
        verify { anyConstructed<Handler>().postDelayed(any(), 1L) }
        set("callDeadlineMs", 61001L)
        controller.updateTrialCountdown()
        verify { callbacks.setTrialCountdown("Free trial duration: 01:01") }
        verify { anyConstructed<Handler>().postDelayed(any(), 1000L) }
    }

    @Test fun testUpdateTrialCountdown_ExpiryEndsCallAndInvalidatesGeneration_BitsUT() {
        set("calling", true); set("callDeadlineMs", 1000L)
        controller.updateTrialCountdown()
        assertFalse(controller.calling)
        assertEquals(1, controller.generation)
        verifyOrder { callbacks.closeCallSettings(); callbacks.prepareRelease(); callbacks.clearCallViews(); callbacks.showHome() }
    }

    @Test fun testEndCall_ClearsSessionAndInvalidatesCallbacks_BitsUT() {
        set("calling", true); set("callSession", JSONObject().put("taskId", "test-task"))
        controller.endCall()
        assertFalse(controller.calling)
        assertNull(controller.callSession)
        assertEquals(1, controller.generation)
        verify { callbacks.showHome() }
    }

    @Test fun testDestroy_CleansViewsWithoutNavigatingHome_BitsUT() {
        set("calling", true)
        controller.destroy()
        assertFalse(controller.calling)
        assertEquals(1, controller.generation)
        verify { callbacks.prepareRelease(); callbacks.clearCallViews() }
        verify(exactly = 0) { callbacks.showHome() }
    }
}
