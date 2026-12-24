package com.byteplus.voicechatdemo.session

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class SessionBackendTest {
    @Test fun testRedactSecrets_RecursesThroughObjectsAndArrays_BitsUT() {
        val nested = JSONObject().put("APIKey", "test-key").put("text", "safe")
        val json = JSONObject().put("Token", "test-token")
            .put("children", JSONArray().put(nested))
            .put("ExtraHeader", JSONObject().put("Authorization", "test-auth"))
            .put("roomId", "test-room")
        SessionBackend.redactSecrets(json)
        assertEquals("[REDACTED]", json.getString("Token"))
        assertEquals("[REDACTED]", nested.getString("APIKey"))
        assertEquals("[REDACTED]", json.getString("ExtraHeader"))
        assertEquals("test-room", json.getString("roomId"))
        assertEquals("safe", nested.getString("text"))
        assertFalse(json.toString().contains("test-key"))
    }

    @Test fun testRedactSecrets_CaseInsensitiveSensitiveKeysAndPrimitiveInputs_BitsUT() {
        val json = JSONObject()
        val keys = listOf("PASSWORD", "clientSecret", "cookie", "Authorization", "Url", "Voice",
            "SystemMessages", "UserMessages", "Instructions", "WelcomeMessage", "ParamsString", "ExtraData")
        keys.forEach { json.put(it, "test-secret") }
        SessionBackend.redactSecrets(json)
        keys.forEach { assertEquals(it, "[REDACTED]", json.getString(it)) }
        SessionBackend.redactSecrets(null)
        SessionBackend.redactSecrets("safe")
        SessionBackend.redactSecrets(JSONArray().put(1).put(JSONObject.NULL))
    }
}
