package com.byteplus.voicechatdemo.session

import android.app.Activity
import android.content.Context
import android.util.Log
import io.mockk.*
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import java.util.UUID

class RtcControllerTest {
    private lateinit var controller: RtcController
    private val tokenRequest = slot<JSONObject>()

    @Before fun setUp() {
        val activity = mockk<Activity>()
        every { activity.getSystemService(Context.AUDIO_SERVICE) } returns null
        controller = RtcController(activity, mockk())
        mockkObject(SessionBackend)
        mockkStatic(Log::class)
        every { Log.d(any(), any()) } returns 0
        every { Log.e(any(), any()) } returns 0
        every { SessionBackend.request("GET", any(), null, any()) } returns
            JSONObject().put("Result", JSONObject().put("AppId", "test-app"))
        every { SessionBackend.request("POST", "proxyRTCToken", capture(tokenRequest), any()) } returns
            JSONObject().put("Result", JSONObject().put("Token", "test-token"))
    }

    @After fun tearDown() = unmockkAll()

    @Test fun testCreateSession_CascadePreservesTokenRequestIdentity_BitsUT() {
        val result = controller.createSession(false)!!
        assertEquals("test-app", result.getString("appId"))
        assertEquals("test-token", result.getString("token"))
        assertEquals(result.getString("userId"), result.getString("taskId"))
        UUID.fromString(result.getString("roomId"))
        UUID.fromString(result.getString("userId"))
        assertEquals(result.getString("roomId"), tokenRequest.captured.getString("room_id"))
        assertEquals(result.getString("userId"), tokenRequest.captured.getString("user_id"))
        assertEquals("oversea", tokenRequest.captured.getString("Area"))
        verifyOrder {
            SessionBackend.request("GET", "getAIGCConfig?Env=online&Area=oversea", null, false)
            SessionBackend.request("POST", "proxyRTCToken", any(), false)
        }
    }

    @Test fun testCreateSession_RealtimeRoomFormatAndEnvironment_BitsUT() {
        val result = controller.createSession(true)!!
        assertTrue(result.getString("roomId").matches(Regex("livekit-test-[0-9]{9}")))
        verify { SessionBackend.request("GET", any(), null, true) }
        verify { SessionBackend.request("POST", "proxyRTCToken", any(), true) }
    }

    @Test fun testCreateSession_EmptyAppIdStopsBeforeTokenRequest_BitsUT() {
        every { SessionBackend.request("GET", any(), null, any()) } returns
            JSONObject().put("Result", JSONObject().put("AppId", ""))
        assertThrows(IllegalStateException::class.java) { controller.createSession(false) }
        verify(exactly = 0) { SessionBackend.request("POST", any(), any(), any()) }
    }

    @Test fun testCreateSession_EmptyTokenAndTransportFailurePropagate_BitsUT() {
        every { SessionBackend.request("POST", any(), any(), any()) } returns
            JSONObject().put("Result", JSONObject().put("Token", ""))
        assertThrows(IllegalStateException::class.java) { controller.createSession(false) }
        val failure = IllegalStateException("test transport failure")
        every { SessionBackend.request("GET", any(), null, any()) } throws failure
        assertSame(failure, assertThrows(IllegalStateException::class.java) { controller.createSession(false) })
    }

    @Test fun testResetForCall_ClearsMediaState_BitsUT() {
        for (name in listOf("muted", "cameraEnabled", "backCamera", "screenEnabled")) {
            RtcController::class.java.getDeclaredField(name).apply { isAccessible = true }.set(controller, true)
        }
        controller.resetForCall()
        assertFalse(controller.muted)
        assertFalse(controller.cameraEnabled)
        assertFalse(controller.backCamera)
        assertFalse(controller.screenEnabled)
        assertEquals(0, controller.visionStreamType)
    }
}
