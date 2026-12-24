package com.byteplus.voicechatdemo.ui

import android.app.Activity
import android.app.AlertDialog
import android.app.Dialog
import android.graphics.Color
import android.graphics.Typeface
import android.text.InputType
import android.util.Log
import android.view.Gravity
import android.view.View
import android.widget.EditText
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.byteplus.voicechatdemo.Navigation
import com.byteplus.voicechatdemo.R
import com.byteplus.voicechatdemo.UiState
import com.byteplus.voicechatdemo.session.AgentController
import com.byteplus.voicechatdemo.config.AppSettings
import com.byteplus.voicechatdemo.config.TtsVoices

internal class ModelSettingsScreen(
    activity: Activity,
    state: UiState,
    navigation: Navigation,
) : ScreenUi(activity, state, navigation) {
    fun editVoiceType() {
        if (draft.realtime) {
            val voices =
                arrayOf<String>(
                    "alloy",
                    "ash",
                    "ballad",
                    "coral",
                    "echo",
                    "sage",
                    "shimmer",
                    "verse",
                )
            val labels =
                arrayOf<String>(
                    "Alloy",
                    "Ash",
                    "Ballad",
                    "Coral",
                    "Echo",
                    "Sage",
                    "Shimmer",
                    "Verse",
                )
            showSelectionSheet(
                "TTS · VoiceType",
                "OpenAI",
                labels,
                null,
                null,
                java.util.Arrays.asList<String?>(*voices!!)!!.indexOf(draft.voiceType),
                { index ->
                    draft.voiceType = voices!![index]
                    refreshConfigurationViews()
                },
            )
        } else {
            showTtsVoiceSelection(draft.ttsProvider)
        }
    }

    private fun showTtsVoiceSelection(group: String, existing: SelectionSheet? = null) {
        val voices = TtsVoices.options(group, draft.character)
        val names: Array<String>?
        val descriptions: Array<String>?
        if (TtsVoices.CUSTOM == group) {
            names = arrayOf<String>("Configure custom Seed voice")
            descriptions = arrayOf<String>("Enter your Voice ID and Seed TTS version")
        } else {
            names = Array<String>(voices!!.size) { "" }
            descriptions = Array<String>(voices!!.size) { "" }
            for (i in voices!!.indices) {
                names!![i] = voices!![i]!![0]
                descriptions!![i] = voices!![i]!![2]
            }
        }
        val logo =
            when (group) {
                TtsVoices.OPENAI -> R.drawable.bg_openai_logo
                TtsVoices.GOOGLE -> R.drawable.bg_google_logo
                TtsVoices.AMAZON -> R.drawable.bg_aws_logo
                else -> 0
            }
        val thumbnails =
            if (logo != 0) IntArray(names!!.size) { logo } else null
        showSelectionSheet(
            "TTS · VoiceType",
            group,
            names,
            descriptions,
            thumbnails,
            if (group == draft.ttsProvider)
                java.util.Arrays.asList<String?>(*names!!)!!.indexOf(draft.voiceType)
            else -1,
            { index ->
                if (TtsVoices.CUSTOM == group) editCustomTts()
                else {
                    draft.ttsProvider = group
                    draft.voiceType = names!![index]!!
                    refreshConfigurationViews()
                }
            },
            existing,
        )
    }

    private fun editCustomTts() {
        val form = column()
        form!!.setPadding(dp(18f), 0, dp(18f), 0)
        val version = text("Seed TTS " + draft.customSeedVersion + "  ›", 16, WHITE, false)
        version!!.setGravity(Gravity.CENTER_VERTICAL)
        form!!.addView(version, LinearLayout.LayoutParams(-1, dp(52f)))
        version!!.setOnClickListener({ v ->
            version!!.setText(
                if (version!!.getText().toString().contains("2.0")) "Seed TTS 1.0  ›"
                else "Seed TTS 2.0  ›"
            )
        })
        val voice = field(draft.customVoiceId, "Voice ID")
        form!!.addView(voice, LinearLayout.LayoutParams(-1, dp(54f)))
        val dialog =
            AlertDialog.Builder(activity)
                .setTitle("Custom TTS")!!
                .setView(form)!!
                .setNegativeButton("Cancel", null)!!
                .setPositiveButton("Confirm", null)!!
                .create()
        dialog!!.setOnShowListener({ ignored ->
            dialog!!
                .getButton(AlertDialog.BUTTON_POSITIVE)!!
                .setOnClickListener({ v ->
                    val id = voice!!.getText().toString().trim({ it <= ' ' })
                    if (id!!.isEmpty()) {
                        voice!!.setError("Voice ID is required")
                        return@setOnClickListener
                    }
                    draft.customSeedVersion =
                        if (version!!.getText().toString().contains("1.0")) "1.0" else "2.0"
                    draft.customVoiceId = id
                    draft.ttsProvider = TtsVoices.CUSTOM
                    draft.voiceType = id
                    dialog!!.dismiss()
                    refreshConfigurationViews()
                })
        })
        dialog!!.show()
    }

    private fun showGatewaySettings(
        items: LinearLayout?,
        sheet: LinearLayout?,
        dialog: Dialog?,
        asr: Boolean,
    ) {
        val note =
            text(
                "Credentials are kept only for this session. Prefer wss:// on untrusted networks.",
                13,
                MUTED,
                false,
            )
        items!!.addView(note)
        gap(items, 12)
        val labels =
            if (asr)
                arrayOf<String>(
                    "Gateway WebSocket URL",
                    "API Key",
                    "ExtraData (JSON object, optional)",
                    "ExtraHeader (JSON object, optional)",
                )
            else
                arrayOf<String>(
                    "Gateway WebSocket URL",
                    "API Key",
                    "Voice",
                    "Pitch (optional)",
                    "Speed (optional)",
                    "Volume (optional)",
                    "ExtraData (JSON object, optional)",
                    "ExtraHeader (JSON object, optional)",
                )
        val values =
            if (asr)
                arrayOf<String>(
                    draft.asrGatewayUrl,
                    draft.asrGatewayKey,
                    draft.asrGatewayExtraData,
                    draft.asrGatewayExtraHeader,
                )
            else
                arrayOf<String>(
                    draft.gatewayUrl,
                    draft.gatewayKey,
                    draft.gatewayVoice,
                    draft.gatewayPitch,
                    draft.gatewaySpeed,
                    draft.gatewayVolume,
                    draft.gatewayExtraData,
                    draft.gatewayExtraHeader,
                )
        val hints =
            if (asr) arrayOf<String>("ws:// or wss://", "Enter API Key", "{}", "{}")
            else
                arrayOf<String>(
                    "ws:// or wss://",
                    "Enter API Key",
                    "Enter Voice",
                    "Enter Pitch",
                    "Enter Speed",
                    "Enter Volume",
                    "{}",
                    "{}",
                )
        val inputs = arrayOfNulls<EditText?>(labels.size)
        for (i in labels.indices) {
            items!!.addView(text(labels[i], 14, WHITE, false))
            gap(items, 5)
            inputs[i] = field(values[i], hints[i])
            if (i == 1)
                inputs[i]!!.setInputType(
                    (InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD)
                )
            if (!asr && i >= 3 && i <= 5)
                inputs[i]!!.setInputType(
                    (InputType.TYPE_CLASS_NUMBER or
                        InputType.TYPE_NUMBER_FLAG_DECIMAL or
                        InputType.TYPE_NUMBER_FLAG_SIGNED)
                )
            if (i >= (if (asr) 2 else 6)) {
                inputs[i]!!.setInputType(
                    InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
                )
                inputs[i]!!.setSingleLine(false)
                inputs[i]!!.setGravity(Gravity.TOP)
                inputs[i]!!.setPadding(dp(16f), dp(12f), dp(16f), dp(12f))
            }
            items!!.addView(
                inputs[i],
                LinearLayout.LayoutParams(
                    -1,
                    dp((if (i >= (if (asr) 2 else 6)) 57 else 48).toFloat()),
                ),
            )
            gap(items, 10)
        }
        val buttons = LinearLayout(activity)
        buttons.setGravity(Gravity.RIGHT or Gravity.CENTER_VERTICAL)
        sheet!!.addView(buttons, LinearLayout.LayoutParams(-1, dp(64f)))
        val cancel = text("Cancel", 15, WHITE, false)
        cancel!!.setGravity(Gravity.CENTER)
        cancel!!.setBackground(shape(-0xd6d7cc, 12))
        buttons.addView(cancel, LinearLayout.LayoutParams(dp(100f), dp(48f)))
        cancel!!.setOnClickListener({ v -> dialog!!.dismiss() })
        val spacer = View(activity)
        buttons.addView(spacer, LinearLayout.LayoutParams(dp(10f), 1))
        val save = text("Save", 15, WHITE, true)
        save!!.setGravity(Gravity.CENTER)
        save!!.setBackground(shape(PURPLE, 12))
        buttons.addView(save, LinearLayout.LayoutParams(dp(100f), dp(48f)))
        save!!.setOnClickListener({ v ->
            val url = inputs[0]!!.getText().toString().trim({ it <= ' ' })
            try {
                val parsed = java.net.URI(url)
                if (
                    (!("ws" == parsed.getScheme() || "wss" == parsed.getScheme()) ||
                        parsed.getHost() == null ||
                        parsed.getUserInfo() != null ||
                        parsed.getFragment() != null)
                ) {
                    Log.e("ModelSettingsScreen", "[VoiceChatDemo] AI Gateway requires a valid WebSocket URL.")
                    throw IllegalArgumentException()
                }
            } catch (invalid: Exception) {
                inputs[0]!!.setError("Enter a valid ws:// or wss:// URL")
                return@setOnClickListener
            }

            val key = inputs[1]!!.getText().toString().trim({ it <= ' ' })
            if (key!!.isEmpty()) {
                inputs[1]!!.setError("API Key is required")
                return@setOnClickListener
            }
            if (!asr && inputs[2]!!.getText().toString().trim({ it <= ' ' }).isEmpty()) {
                inputs[2]!!.setError("Voice is required")
                return@setOnClickListener
            }
            run({
                var i = 3
                while (!asr && i <= 5) {
                    val value = inputs[i]!!.getText().toString().trim({ it <= ' ' })
                    if (value!!.isEmpty()) {
                        i++
                        continue
                    }
                    try {
                        if (!java.lang.Double.isFinite(java.lang.Double.parseDouble(value))) {
                            Log.e("ModelSettingsScreen", "[VoiceChatDemo] ${labels[i]} must be a finite number.")
                            throw NumberFormatException()
                        }
                    } catch (invalid: NumberFormatException) {
                        inputs[i]!!.setError(labels[i] + " must be a finite number")
                        return@setOnClickListener
                    }

                    i++
                }
            })
            for (i in (if (asr) 2 else 6) until inputs.size) {
                try {
                    AgentController.gatewayObject(inputs[i]!!.getText().toString(), i == inputs.size - 1)
                } catch (invalid: Exception) {
                    inputs[i]!!.setError(
                        if (i == inputs.size - 1)
                            "Enter a JSON object with valid header names and single-line string values"
                        else "Enter a valid JSON object"
                    )
                    return@setOnClickListener
                }
            }
            if (asr) {
                draft.asrGatewayUrl = url
                draft.asrGatewayKey = key
                draft.asrGatewayExtraData = inputs[2]!!.getText().toString().trim({ it <= ' ' })
                draft.asrGatewayExtraHeader = inputs[3]!!.getText().toString().trim({ it <= ' ' })
                draft.asrModel = "AI Gateway"
            } else {
                draft.gatewayUrl = url
                draft.gatewayKey = key
                draft.gatewayVoice = inputs[2]!!.getText().toString().trim({ it <= ' ' })
                draft.gatewayPitch = inputs[3]!!.getText().toString().trim({ it <= ' ' })
                draft.gatewaySpeed = inputs[4]!!.getText().toString().trim({ it <= ' ' })
                draft.gatewayVolume = inputs[5]!!.getText().toString().trim({ it <= ' ' })
                draft.gatewayExtraData = inputs[6]!!.getText().toString().trim({ it <= ' ' })
                draft.gatewayExtraHeader = inputs[7]!!.getText().toString().trim({ it <= ' ' })
                draft.ttsProvider = TtsVoices.GATEWAY
                draft.voiceType = draft.gatewayVoice
            }
            dialog!!.dismiss()
            refreshConfigurationViews()
        })
    }

    fun isArkModel(model: String?): Boolean {
        return java.util.Arrays.asList<String?>(*MODELS)!!.contains(model)
    }

    fun supportsLlmTools(model: String?): Boolean {
        return isArkModel(model) || "Custom" == model
    }

    fun llmGroup(model: String?): String {
        if (java.util.Arrays.asList<String?>(*OPENAI_MODELS)!!.contains(model)) return "OpenAI"
        if (java.util.Arrays.asList<String?>(*GOOGLE_MODELS)!!.contains(model)) return "Google"
        return if ("Custom" == model) "Custom" else "ModelArk"
    }

    fun asrGroup(model: String): String {
        if ("BytePlus ModelArk" == model) return "Seed ASR 2.0"
        if ("Custom" == model) return "Seed ASR 1.0"
        return model
    }

    private fun asrProviders(): Array<String> {
        val excluded =
            when (draft.character) {
                7, 12, 13 -> "Google Speech-to-Text v2"
                9, 16, 18 -> "Google Speech-to-Text v1"
                19 -> "Seed ASR 1.0"
                else -> null
            }
        val providers =
            if (AppSettings.isOtherLanguage(draft.character))
                arrayOf<String>(
                    "Seed ASR 2.0",
                    "Seed ASR 1.0",
                    "AWS Transcribe",
                    "Google Speech-to-Text v1",
                    "Google Speech-to-Text v2",
                    "AI Gateway",
                )
            else arrayOf<String>("Seed ASR 2.0", "Seed ASR 1.0", "AWS Transcribe", "AI Gateway")
        return providers.filterNot { it == excluded }.toTypedArray()
    }

    fun showAsrModelSelection(group: String) =
        showAsrModelSelection(if (group in asrProviders()) group else "Seed ASR 2.0", null)

    private fun showAsrModelSelection(group: String, existing: SelectionSheet?) {
        val options = if ("AI Gateway" == group) Array<String>(0) { "" } else arrayOf<String>(group)
        val logo =
            when (group) {
                "AWS Transcribe" -> R.drawable.bg_aws_logo
                "Google Speech-to-Text v1",
                "Google Speech-to-Text v2" -> R.drawable.bg_google_logo
                else -> 0
            }
        val thumbnails =
            if (logo != 0) IntArray(options.size) { logo } else null
        showSelectionSheet(
            "ASR · Model",
            group,
            options,
            null,
            thumbnails,
            if (group == asrGroup(draft.asrModel)) 0 else -1,
            { index ->
                draft.asrModel = group
                refreshConfigurationViews()
            },
            existing,
        )
    }

    fun showLlmModelSelection(group: String) = showLlmModelSelection(group, null)

    private fun showLlmModelSelection(group: String, existing: SelectionSheet?) {
        val models =
            if ("OpenAI" == group) OPENAI_MODELS
            else if ("Google" == group)
                if (AppSettings.isOtherLanguage(draft.character)) arrayOf<String>(GOOGLE_MODELS[0])
                else GOOGLE_MODELS
            else if ("Custom" == group) Array<String>(0) { "" } else MODELS
        val descriptions =
            if ("OpenAI" == group)
                arrayOf<String>("Multimodal Model", "Multimodal Model · Deep Thinking")
            else if ("Google" == group)
                if (AppSettings.isOtherLanguage(draft.character))
                    arrayOf<String>("Multimodal Model · Deep Thinking")
                else
                    arrayOf<String>(
                        "Multimodal Model · Deep Thinking",
                        "Multimodal Model · Deep Thinking",
                    )
            else if ("Custom" == group) Array<String>(0) { "" }
            else
                arrayOf<String>(
                    "Multimodal Model · Deep Thinking",
                    "Multimodal Model · Deep Thinking",
                    "Multimodal Model · Deep Thinking",
                    "Multimodal Model · Deep Thinking",
                    "Multimodal Model · Deep Thinking",
                )
        val logo =
            when (group) {
                "ModelArk" -> R.drawable.bg_ark_logo
                "OpenAI" -> R.drawable.bg_openai_logo
                "Google" -> R.drawable.bg_google_logo
                else -> 0
            }
        val thumbnails =
            if (logo != 0) IntArray(models!!.size) { logo } else null
        showSelectionSheet(
            "LLM · Model",
            group,
            models,
            descriptions,
            thumbnails,
            java.util.Arrays.asList<String?>(*models!!)!!.indexOf(draft.llmModel),
            { index ->
                draft.llmModel = models!![index]
                refreshConfigurationViews()
            },
            existing,
        )
    }

    private fun showCustomLlmSettings(items: LinearLayout?, sheet: LinearLayout?, dialog: Dialog?) {
        items!!.addView(text("Credentials are kept only for this session.", 13, MUTED, false))
        gap(items, 12)
        val labels = arrayOf<String>("Model Name", "Endpoint URL", "API Key")
        val values =
            arrayOf<String>(draft.llmCustomModelName, draft.llmCustomUrl, draft.llmCustomKey)
        val inputs = arrayOfNulls<EditText?>(labels!!.size)
        for (i in labels!!.indices) {
            items!!.addView(text(labels!![i], 14, WHITE, false))
            gap(items, 5)
            inputs[i] = field(values!![i], "Enter " + labels!![i])
            if (i == 2)
                inputs[i]!!.setInputType(
                    (InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD)
                )
            items!!.addView(inputs[i], LinearLayout.LayoutParams(-1, dp(48f)))
            gap(items, 10)
        }
        val buttons = LinearLayout(activity)
        buttons.setGravity(Gravity.RIGHT or Gravity.CENTER_VERTICAL)
        sheet!!.addView(buttons, LinearLayout.LayoutParams(-1, dp(64f)))
        val cancel = text("Cancel", 15, WHITE, false)
        cancel!!.setGravity(Gravity.CENTER)
        cancel!!.setBackground(shape(-0xd6d7cc, 12))
        buttons.addView(cancel, LinearLayout.LayoutParams(dp(100f), dp(48f)))
        cancel!!.setOnClickListener({ v -> dialog!!.dismiss() })
        val spacer = View(activity)
        buttons.addView(spacer, LinearLayout.LayoutParams(dp(10f), 1))
        val save = text("Save", 15, WHITE, true)
        save!!.setGravity(Gravity.CENTER)
        save!!.setBackground(shape(PURPLE, 12))
        buttons.addView(save, LinearLayout.LayoutParams(dp(100f), dp(48f)))
        save!!.setOnClickListener({ v ->
            val name = inputs[0]!!.getText().toString().trim({ it <= ' ' })
            val url = inputs[1]!!.getText().toString().trim({ it <= ' ' })
            val key = inputs[2]!!.getText().toString().trim({ it <= ' ' })
            if (name!!.isEmpty()) {
                inputs[0]!!.setError("Model Name is required")
                return@setOnClickListener
            }
            try {
                AgentController.validateCustomLlmUrl(url)
            } catch (invalid: Exception) {
                inputs[1]!!.setError("Enter a valid HTTPS Endpoint URL")
                return@setOnClickListener
            }

            if (key!!.isEmpty()) {
                inputs[2]!!.setError("API Key is required")
                return@setOnClickListener
            }
            draft.llmCustomModelName = name
            draft.llmCustomUrl = url
            draft.llmCustomKey = key
            draft.llmModel = "Custom"
            dialog!!.dismiss()
            refreshConfigurationViews()
        })
    }

    fun showAvatarSelection() {
        val category =
            if ("My AI Avatar" == draft.avatarRole) "My AI Avatar"
            else if ("None" == draft.avatarRole) "None" else "Akool Avatar"
        val role =
            if ("Alinna · studio" == draft.avatarRole) draft.avatarRole else "Alinna · realistic"
        showAvatarSelection(category, role, draft.avatarId)
    }

    fun showAvatarSelection(category: String, role: String, avatarId: String?) {
        base("avatar")
        val idInput =
            if ("My AI Avatar" == category) field(avatarId, "Please enter the Digital Avatar ID")
            else null
        val page =
            pageWithHeader(
                "Avatar Role",
                "Confirm",
                { if (draft.realtime) navigation.showSettings() else navigation.showCharacterConfig() },
                {
                    if ("My AI Avatar" == category) {
                        val id = idInput!!.getText().toString().trim({ it <= ' ' })
                        if (id!!.isEmpty()) {
                            toast("Please enter the Digital Avatar ID")
                            return@pageWithHeader
                        }
                        draft.avatarId = id
                        draft.avatarRole = "My AI Avatar"
                    } else {
                        draft.avatarRole = if ("None" == category) "None" else role
                    }
                    if (draft.realtime) navigation.showSettings() else navigation.showCharacterConfig()
                },
            )
        val body = scrollBody(page)
        gap(body, 24)
        val tabs = LinearLayout(activity)
        tabs.setBackground(shape(-0xf0f0eb, 30))
        body!!.addView(tabs)
        tab(
            tabs,
            "None",
            "None" == category,
            {
                showAvatarSelection(
                    "None",
                    role,
                    if (idInput == null) avatarId else idInput!!.getText().toString(),
                )
            },
        )
        tab(
            tabs,
            "Akool Avatar",
            "Akool Avatar" == category,
            {
                showAvatarSelection(
                    "Akool Avatar",
                    role,
                    if (idInput == null) avatarId else idInput!!.getText().toString(),
                )
            },
        )
        tab(
            tabs,
            "My AI Avatar",
            "My AI Avatar" == category,
            {
                showAvatarSelection(
                    "My AI Avatar",
                    role,
                    if (idInput == null) avatarId else idInput!!.getText().toString(),
                )
            },
        )
        gap(body, 20)
        if ("My AI Avatar" == category) {
            val options = card(body)
            val provider = settingRow(options, "Avatar Provider", "Akool Avatar", "⌃\n⌄", {})
            provider!!.setOnClickListener({ v ->
                showDropdown(provider, arrayOf<String>("Akool Avatar"), 0, { index -> })
            })
            gap(options, 20)
            heading(options, "Customise Digital Avatar *")
            val inputBackground = shape(-0xefefeb, 25)
            inputBackground!!.setStroke(dp(1f), Color.rgb(78, 74, 91))
            idInput!!.setBackground(inputBackground)
            options!!.addView(idInput, LinearLayout.LayoutParams(-1, dp(58f)))
            gap(options, 16)
        } else if ("Akool Avatar" == category) {
            val roles = arrayOf<String>("Alinna · realistic", "Alinna · studio")
            val descriptions = arrayOf<String>("Realistic background", "Studio background")
            for (index in roles!!.indices) {
                val selectedRole = roles!![index]
                val option = column()
                option!!.setPadding(dp(16f), dp(15f), dp(16f), dp(15f))
                val background = shape(PANEL, 18)
                background!!.setStroke(
                    dp(1f),
                    if (selectedRole == role) PURPLE else Color.rgb(78, 74, 91),
                )
                option!!.setBackground(background)
                val params = LinearLayout.LayoutParams(-1, dp(88f))
                params.bottomMargin = dp(12f)
                body!!.addView(option, params)
                option!!.addView(text(selectedRole, 16, WHITE, true))
                gap(option, 6)
                option!!.addView(text(descriptions!![index], 12, MUTED, false))
                option!!.setOnClickListener({ v ->
                    showAvatarSelection("Akool Avatar", selectedRole, avatarId)
                })
            }
        }
    }

    private class SelectionSheet(
        val dialog: Dialog,
        val sheet: LinearLayout,
        val categories: LinearLayout,
        val scroll: ScrollView,
        val items: LinearLayout,
        var group: String,
    ) {
        val fixedChildCount = sheet.childCount
    }

    private fun showSelectionSheet(
        title: String?,
        group: String,
        options: Array<String>?,
        details: Array<String>?,
        thumbnails: IntArray?,
        selected: Int,
        action: Select?,
        existing: SelectionSheet? = null,
    ) {
        if (existing != null) {
            if (existing.group == group) return
            existing.group = group
            for (i in 0 until existing.categories.childCount) {
                val option = existing.categories.getChildAt(i) as TextView
                val active = option.text.toString() == group
                option.setTextColor(if (active) WHITE else MUTED)
                option.setTypeface(null, if (active) Typeface.BOLD else Typeface.NORMAL)
                option.background = if (active) shape(-0xb6bab1, 25) else null
            }
            while (existing.sheet.childCount > existing.fixedChildCount) {
                existing.sheet.removeViewAt(existing.sheet.childCount - 1)
            }
            existing.items.removeAllViews()
            populateSelectionSheet(
                existing, title, group, options, details, thumbnails, selected, action
            )
            existing.scroll.scrollTo(0, 0)
            return
        }
        val dialog = Dialog(activity)
        lateinit var selection: SelectionSheet
        val sheet = column()
        sheet!!.setPadding(dp(16f), dp(12f), dp(16f), dp(20f))
        sheet!!.setBackground(shape(-0xeaeae1, 24))
        sheet!!.setClipToOutline(true)

        val header = LinearLayout(activity)
        header.setGravity(Gravity.CENTER_VERTICAL)
        sheet!!.addView(header, LinearLayout.LayoutParams(-1, dp(58f)))
        val back = text("‹", 36, WHITE, false)
        back!!.setGravity(Gravity.CENTER)
        header.addView(back, LinearLayout.LayoutParams(dp(44f), -1))
        back!!.setOnClickListener({ v -> dialog.dismiss() })
        val label = text(title, 18, WHITE, true)
        label!!.setGravity(Gravity.CENTER)
        header.addView(label, LinearLayout.LayoutParams(0, -1, 1f))
        val close = text("×", 30, WHITE, false)
        close!!.setGravity(Gravity.CENTER)
        header.addView(close, LinearLayout.LayoutParams(dp(44f), -1))
        close!!.setOnClickListener({ v -> dialog.dismiss() })

        gap(sheet, 12)
        val categories = LinearLayout(activity)
        if ("TTS · VoiceType" == title && !draft.realtime) {
            val groupScroll = HorizontalScrollView(activity)
            groupScroll.setHorizontalScrollBarEnabled(false)
            sheet!!.addView(groupScroll)
            groupScroll.addView(categories)
            for (ttsGroup in TtsVoices.groups(draft.character)) {
                val option =
                    text(ttsGroup, 12, if (ttsGroup == group) WHITE else MUTED, ttsGroup == group)
                option!!.setGravity(Gravity.CENTER)
                if (ttsGroup == group) option!!.setBackground(shape(-0xb6bab1, 25))
                categories.addView(option, LinearLayout.LayoutParams(dp(116f), dp(40f)))
                option!!.setOnClickListener({ v ->
                    showTtsVoiceSelection(ttsGroup, selection)
                })
            }
            val position =
                java.util.Arrays.asList<String?>(*TtsVoices.groups(draft.character))!!.indexOf(
                    group
                )
            if (position > 2)
                groupScroll.post({ groupScroll.scrollTo(dp((116 * (position - 2)).toFloat()), 0) })
        } else if ("ASR · Model" == title) {
            val providers = asrProviders()
            val groupScroll = HorizontalScrollView(activity)
            groupScroll.setHorizontalScrollBarEnabled(false)
            sheet!!.addView(groupScroll)
            groupScroll.addView(categories)
            for (provider in providers) {
                val option =
                    text(provider, 12, if (provider == group) WHITE else MUTED, provider == group)
                option!!.setGravity(Gravity.CENTER)
                if (provider == group) option!!.setBackground(shape(-0xb6bab1, 25))
                categories.addView(option, LinearLayout.LayoutParams(dp(118f), dp(40f)))
                option!!.setOnClickListener({ v ->
                    showAsrModelSelection(provider, selection)
                })
            }
            val position = java.util.Arrays.asList<String?>(*providers!!)!!.indexOf(group)
            if (position > 2)
                groupScroll.post({ groupScroll.scrollTo(dp((118 * (position - 2)).toFloat()), 0) })
        } else {
            sheet!!.addView(categories)
        }
        if ("LLM · Model" == title) {
            categories.setLayoutParams(LinearLayout.LayoutParams(-1, -2))
            categories.setBackground(shape(-0xf0f0eb, 25))
            tab(
                categories,
                "ModelArk",
                "ModelArk" == group,
                {
                    showLlmModelSelection("ModelArk", selection)
                },
            )
            tab(
                categories,
                "OpenAI",
                "OpenAI" == group,
                {
                    showLlmModelSelection("OpenAI", selection)
                },
            )
            tab(
                categories,
                "Google",
                "Google" == group,
                {
                    showLlmModelSelection("Google", selection)
                },
            )
            tab(
                categories,
                "Custom",
                "Custom" == group,
                {
                    showLlmModelSelection("Custom", selection)
                },
            )
        } else if (("ASR · Model" != title && ("TTS · VoiceType" != title || draft.realtime))) {
            val category = text(group, 12, WHITE, true)
            category!!.setGravity(Gravity.CENTER)
            category!!.setPadding(dp(14f), 0, dp(14f), 0)
            category!!.setBackground(shape(-0xbdbdb3, 25))
            categories.addView(category, LinearLayout.LayoutParams(-2, dp(40f)))
        }
        gap(sheet, 20)
        val scroll = ScrollView(activity)
        scroll.setVerticalScrollBarEnabled(false)
        sheet!!.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1f))
        val items = column()
        scroll.addView(items)
        selection = SelectionSheet(dialog, sheet, categories, scroll, items, group)
        populateSelectionSheet(selection, title, group, options, details, thumbnails, selected, action)

        dialog.setContentView(sheet)
        dialog.show()
        val window = dialog.getWindow()
        if (window != null) {
            window!!.setBackgroundDrawableResource(android.R.color.transparent)
            window!!.setGravity(Gravity.BOTTOM)
            window!!.setLayout(-1, (activity.getResources().getDisplayMetrics().heightPixels * .86f).toInt())
            window!!.setDimAmount(.65f)
        }
    }

    private fun populateSelectionSheet(
        selection: SelectionSheet,
        title: String?,
        group: String,
        options: Array<String>?,
        details: Array<String>?,
        thumbnails: IntArray?,
        selected: Int,
        action: Select?,
    ) {
        val dialog = selection.dialog
        val sheet = selection.sheet
        val items = selection.items
        if ("TTS · VoiceType" == title && TtsVoices.GATEWAY == group && !draft.realtime) {
            showGatewaySettings(items, sheet, dialog, false)
        } else if ("ASR · Model" == title && "AI Gateway" == group) {
            showGatewaySettings(items, sheet, dialog, true)
        } else if ("LLM · Model" == title && "Custom" == group) {
            showCustomLlmSettings(items, sheet, dialog)
        }
        for (index in options!!.indices) {
            val choice = index
            val row = LinearLayout(activity)
            row.setGravity(Gravity.CENTER_VERTICAL)
            row.setPadding(dp(14f), dp(10f), dp(14f), dp(10f))
            val background = shape(if (index == selected) -0xd6dbca else PANEL, 18)
            background!!.setStroke(dp(1f), if (index == selected) -0x547f01 else -0xaaaea1)
            row.setBackground(background)
            val margin = LinearLayout.LayoutParams(-1, -2)
            margin.bottomMargin = dp(12f)
            items!!.addView(row, margin)
            if (thumbnails != null) {
                val thumbnail = image(thumbnails!![index], 44, 44)
                thumbnail.setScaleType(ImageView.ScaleType.FIT_CENTER)
                row.addView(thumbnail)
                val spacer = View(activity)
                row.addView(spacer, LinearLayout.LayoutParams(dp(12f), 1))
            }
            val labels = column()
            row.addView(labels, LinearLayout.LayoutParams(0, -2, 1f))
            labels!!.addView(text(options!![index], 15, WHITE, index == selected))
            if (details != null) {
                gap(labels, 5)
                labels!!.addView(text(details!![index], 12, MUTED, false))
            }
            row.setMinimumHeight(dp((if (details == null) 68 else 78).toFloat()))
            row.setOnClickListener({ v ->
                dialog.dismiss()
                action!!.picked(choice)
            })
        }

        if (
            ("TTS · VoiceType" == title && TtsVoices.GATEWAY == group ||
                "ASR · Model" == title && "AI Gateway" == group ||
                "LLM · Model" == title && "Custom" == group)
        ) {
            dialog.window?.setSoftInputMode(
                android.view.WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
            )
        }
    }

    companion object {
        private val MODELS: Array<String> =
            arrayOf<String>(
                "Dola-Seed-2.1-turbo | 260628",
                "Dola-Seed-2.0-pro | 260328",
                "Dola-Seed-2.0-mini | 260215",
            )
        private val OPENAI_MODELS: Array<String> = arrayOf<String>("GPT-4o", "GPT-5.1")
        private val GOOGLE_MODELS: Array<String> = arrayOf<String>("Gemini-3.5-flash-lite")
    }
}
