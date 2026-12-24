package com.byteplus.voicechatdemo.ui

import android.app.Activity
import android.app.Dialog
import android.graphics.Color
import android.graphics.Typeface
import android.util.Log
import android.view.Gravity
import android.view.View
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.PopupWindow
import android.widget.ScrollView
import android.widget.TextView
import com.byteplus.voicechatdemo.Navigation
import com.byteplus.voicechatdemo.R
import com.byteplus.voicechatdemo.UiState
import com.byteplus.voicechatdemo.config.AppSettings
import com.byteplus.voicechatdemo.config.TtsVoices
import org.json.JSONArray
import org.json.JSONObject

internal class SettingsScreen(
    activity: Activity,
    state: UiState,
    navigation: Navigation,
    private val models: ModelSettingsScreen,
) : ScreenUi(activity, state, navigation) {
    private var editingMcp = -1

    private fun restoreConfigurationPage(destination: String): Boolean {
        val page = configurationPages[destination] ?: return false
        base(destination)
        root!!.addView(page, FrameLayout.LayoutParams(-1, -1))
        refreshConfigurationViews()
        return true
    }

    fun showSettings() {
        if (restoreConfigurationPage("settings")) return
        base("settings")
        val page =
            pageWithHeader(
                "Settings",
                "Confirm",
                { if (callRoot != null) navigation.closeCallSettings() else navigation.showHome() },
                {
                    navigation.confirmSettings()
                },
            )
        val body = scrollBody(page)
        gap(body, 15)
        val modeCard = card(body)
        val modeRow =
            settingRow(
                modeCard,
                "Current mode",
                if (draft.realtime) "End-to-end solution" else "Cascade mode",
                "⌃\n⌄",
                { showModeDropdown(modeCard) },
            )
        bindSettingValue(modeRow) { if (draft.realtime) "End-to-end solution" else "Cascade mode" }
        gap(body, 28)
        val cascade = column()
        body.addView(cascade)
        bindConfigurationView {
            cascade.visibility = if (draft.realtime) View.GONE else View.VISIBLE
        }
        run {
            val body = cascade
            val characterHeading = LinearLayout(activity)
            characterHeading.setGravity(Gravity.CENTER_VERTICAL)
            body!!.addView(characterHeading)
            val characterTitle = text("AI character selection", 12, MUTED, false)
            characterHeading.addView(characterTitle, LinearLayout.LayoutParams(0, -2, 1f))
            val allCharacters = text("All  ›", 12, MUTED, false)
            allCharacters!!.setGravity(Gravity.CENTER_VERTICAL or Gravity.RIGHT)
            characterHeading.addView(allCharacters, LinearLayout.LayoutParams(dp(64f), dp(34f)))
            allCharacters!!.setOnClickListener({ v -> showCharacterSheet(true) })
            gap(body, 10)
            val characters = card(body)
            val tabs = LinearLayout(activity)
            tabs.setBackground(shape(-0xf0f0eb, 30))
            characters!!.addView(tabs)
            val defaultTab =
                tab(
                    tabs,
                    "Chinese / English",
                    !draft.otherLanguages,
                    {
                        draft.otherLanguages = false
                        refreshConfigurationViews()
                    },
                )
            val otherTab =
                tab(
                    tabs,
                    "Other Languages / Dialects",
                    draft.otherLanguages,
                    {
                        draft.otherLanguages = true
                        refreshConfigurationViews()
                    },
                )
            gap(characters, 14)
            val avatarScroll = HorizontalScrollView(activity)
            avatarScroll.setHorizontalScrollBarEnabled(false)
            characters!!.addView(avatarScroll)
            val avatars = LinearLayout(activity)
            avatars.setGravity(Gravity.CENTER_VERTICAL)
            avatarScroll.addView(avatars)
            fun populateCharacters() {
                avatars.removeAllViews()
                if (draft.otherLanguages) {
                    for (index in OTHER_LANGUAGE_ORDER) {
                        characterOption(avatars, NAMES[index], index, draft.character == index)
                    }
                } else {
                    characterOption(
                        avatars,
                        "Customize",
                        AppSettings.CUSTOM_CHARACTER,
                        draft.character == AppSettings.CUSTOM_CHARACTER,
                    )
                    for (index in 0..2) {
                        characterOption(avatars, NAMES[index], index, draft.character == index)
                    }
                    characterOption(avatars, NAMES[4], 4, draft.character == 4)
                    characterOption(avatars, NAMES[5], 5, draft.character == 5)
                }
            }
            populateCharacters()
            var displayedOther = draft.otherLanguages
            var displayedCharacter = -1
            bindConfigurationView {
                val revealSelected =
                    displayedCharacter != draft.character || displayedOther != draft.otherLanguages
                for ((button, selected) in
                    listOf(defaultTab to !draft.otherLanguages, otherTab to draft.otherLanguages)) {
                    button.setTextColor(if (selected) WHITE else MUTED)
                    button.setTypeface(null, if (selected) Typeface.BOLD else Typeface.NORMAL)
                    button.background = if (selected) shape(-0xb6bab1, 25) else null
                }
                if (displayedOther != draft.otherLanguages) {
                    displayedOther = draft.otherLanguages
                    populateCharacters()
                    avatarScroll.scrollTo(0, 0)
                }
                for (i in 0 until avatars.childCount) {
                    val item = avatars.getChildAt(i) as LinearLayout
                    val selected = item.tag == draft.character
                    styleAvatar(item.getChildAt(0) as ImageView, 51, selected)
                    val caption = item.getChildAt(2) as TextView
                    caption.setTextColor(if (selected) WHITE else MUTED)
                    caption.setTypeface(null, if (selected) Typeface.BOLD else Typeface.NORMAL)
                    if (selected && revealSelected) {
                        avatarScroll.post {
                            avatarScroll.scrollTo(
                                (item.left - (avatarScroll.width - item.width) / 2).coerceAtLeast(0),
                                0,
                            )
                        }
                    }
                }
                displayedCharacter = draft.character
            }
            separator(characters)
            settingRow(characters, "Character configuration", "Edit  ›", { showCharacterConfig() })
            gap(body, 27)
        }
        val realtime = column()
        body.addView(realtime)
        bindConfigurationView {
            realtime.visibility = if (draft.realtime) View.VISIBLE else View.GONE
        }
        run {
            val body = realtime
            val options = card(body)
            val voiceRow =
                settingRow(
                    options,
                    "TTS · VoiceType",
                    if (draft.voiceType.isEmpty()) ""
                    else (Character.toUpperCase(draft.voiceType[0]) + draft.voiceType.substring(1)),
                    true,
                    { models.editVoiceType() },
                )
            bindSettingValue(voiceRow) { draft.voiceType.replaceFirstChar { it.uppercaseChar() } }
            separator(options)
            val avatarRow =
                settingRow(
                    options,
                    "Avatar Role",
                    draft.avatarRole,
                    true,
                    { models.showAvatarSelection() },
                )
            bindSettingValue(avatarRow) { draft.avatarRole }
            gap(body, 24)
            editBox(
                body,
                "Prompt",
                draft.prompt,
                { value -> draft.prompt = value },
                { draft.prompt },
            )
            gap(body, 18)
            editBox(
                body,
                "Welcome speech",
                draft.welcome,
                { value -> draft.welcome = value },
                { draft.welcome },
            )
            gap(body, 25)
        }

        heading(body, "AI Features")
        val features = card(body)
        val thinking = column()
        features.addView(thinking)
        bindConfigurationView {
            thinking.visibility =
                if (!draft.realtime && models.isArkModel(draft.llmModel)) View.VISIBLE else View.GONE
        }
        run {
            val features = thinking
            switchRow(
                features,
                "Deep Thinking",
                "Reason through complex questions",
                { draft.deepThinking },
                { checked -> draft.deepThinking = checked },
            )
            separator(features)
        }
        switchRow(
            features,
            "AI noise reduction",
            "Reduce background noise",
            { draft.aiNoise },
            { checked -> draft.aiNoise = checked },
        )
        val interruption = column()
        features.addView(interruption)
        separator(interruption)
        switchRow(
            interruption,
            "Voice interruption",
            "Interrupt AI while it speaks",
            { draft.interruption },
            { checked -> draft.interruption = checked },
        )
        bindConfigurationView {
            if (draft.realtime) draft.interruption = true
            interruption.visibility = if (draft.realtime) View.GONE else View.VISIBLE
        }
        val webSearch = column()
        features.addView(webSearch)
        bindConfigurationView {
            if (!models.supportsLlmTools(draft.llmModel)) draft.webSearch = false
            webSearch.visibility = if (!draft.realtime) View.VISIBLE else View.GONE
        }
        run {
            val features = webSearch
            separator(features)
            switchRow(
                features,
                "Web search",
                "Requires server-side search resource",
                { draft.webSearch },
                { checked ->
                    if (checked && !models.supportsLlmTools(draft.llmModel)) {
                        draft.webSearch = false
                        showWebSearchNotice(webSearch)
                    } else draft.webSearch = checked
                },
            )
        }
        gap(body, 28)
        heading(body, "General")
        val general = card(body)
        switchRow(
            general,
            "Subtitle",
            "Show live conversation text",
            { draft.subtitle },
            { checked -> draft.subtitle = checked },
        )
        val mcpSection = column()
        body.addView(mcpSection)
        bindConfigurationView {
            mcpSection.visibility =
                if (!draft.realtime && models.supportsLlmTools(draft.llmModel)) View.VISIBLE else View.GONE
        }
        run {
            val body = mcpSection
            gap(body, 28)
            heading(body, "MCP configuration")
            val entries = card(body)
            var displayedMcp: String? = null
            bindConfigurationView {
                val current = draft.mcp.toString()
                if (displayedMcp != current) {
                    displayedMcp = current
                    entries.removeAllViews()
                    settingRow(
                        entries,
                        "Add MCP",
                        "＋",
                        {
                            editingMcp = -1
                            showMcpEditor()
                        },
                    )
                    for (index in 0 until draft.mcp.length()) {
                        val item = draft.mcp.optJSONObject(index)
                        if (item == null) continue
                        val position = index
                        separator(entries)
                        settingRow(
                            entries,
                            item!!.optString("name"),
                            item!!.optString("url")!! + "  ›",
                            {
                                editingMcp = position
                                showMcpEditor()
                            },
                        )
                    }
                }
            }
        }
        gap(body, 27)
        val note = text("Free trial duration  ·  30 Minutes", 14, -0x282d1d, true)
        note!!.setGravity(Gravity.CENTER_VERTICAL)
        note!!.setPadding(dp(15f), 0, 0, 0)
        note!!.setBackground(shape(-0xd7dccc, 12))
        body!!.addView(note, LinearLayout.LayoutParams(-1, dp(55f)))
        gap(body, 25)
    }

    fun agentConfigChanged(before: AppSettings?, after: AppSettings?): Boolean {
        if (
            (before!!.llmModel != after!!.llmModel ||
                before!!.asrModel != after!!.asrModel ||
                before!!.asrGatewayUrl != after!!.asrGatewayUrl ||
                before!!.asrGatewayKey != after!!.asrGatewayKey ||
                before!!.asrGatewayExtraData != after!!.asrGatewayExtraData ||
                before!!.asrGatewayExtraHeader != after!!.asrGatewayExtraHeader ||
                before!!.gatewayUrl != after!!.gatewayUrl ||
                before!!.gatewayKey != after!!.gatewayKey ||
                before!!.gatewayVoice != after!!.gatewayVoice ||
                before!!.gatewayPitch != after!!.gatewayPitch ||
                before!!.gatewaySpeed != after!!.gatewaySpeed ||
                before!!.gatewayVolume != after!!.gatewayVolume ||
                before!!.gatewayExtraData != after!!.gatewayExtraData ||
                before!!.gatewayExtraHeader != after!!.gatewayExtraHeader ||
                before!!.llmCustomModelName != after!!.llmCustomModelName ||
                before!!.llmCustomUrl != after!!.llmCustomUrl ||
                before!!.llmCustomKey != after!!.llmCustomKey)
        )
            return true
        try {
            val oldConfig = before!!.toJson()
            val newConfig = after!!.toJson()
            for (key in arrayOf<String>("subtitle", "aiNoise")) {
                oldConfig!!.remove(key)
                newConfig!!.remove(key)
            }
            return oldConfig!!.toString() != newConfig!!.toString()
        } catch (error: Exception) {
            Log.e("SettingsScreen", "[VoiceChatDemo] Failed to compare Agent configurations. type=${error.javaClass.simpleName}")
            throw IllegalStateException(error)
        }
    }

    private fun characterOption(
        parent: LinearLayout?,
        name: String?,
        index: Int,
        selected: Boolean,
    ) {
        val item = column()
        item.tag = index
        item!!.setGravity(Gravity.CENTER_HORIZONTAL)
        parent!!.addView(item, LinearLayout.LayoutParams(dp(86f), dp(90f)))
        item!!.addView(avatar(AVATARS[index], 51, selected))
        gap(item, 7)
        val caption = text(name, 11, if (selected) WHITE else MUTED, selected)
        caption!!.setSingleLine()
        caption!!.setEllipsize(android.text.TextUtils.TruncateAt.END)
        caption!!.setGravity(Gravity.CENTER)
        item!!.addView(caption)
        item!!.setOnClickListener({ v -> selectSettingsCharacter(index) })
    }

    private fun selectSettingsCharacter(index: Int) {
        draft.selectCharacter(index)
        refreshConfigurationViews()
    }

    private fun showModeDropdown(anchor: View?) {
        showDropdown(
            anchor,
            arrayOf<String>("Cascade mode", "End-to-end solution"),
            if (draft.realtime) 1 else 0,
            { index ->
                if (draft.realtime != (index == 1)) {
                    draft.realtime = index == 1
                    draft.webSearch = false
                    draft.voiceType = if (draft.realtime) "alloy" else "Pearl"
                    draft.ttsProvider = TtsVoices.SEED_2
                    if (draft.realtime) {
                        val defaults = AppSettings()
                        draft.prompt = defaults.prompt.trim()
                        draft.welcome = defaults.welcome
                    }
                    refreshConfigurationViews()
                }
            },
        )
    }

    private fun showWebSearchNotice(anchor: View) {
        val message =
            text(
                "Web search (AskEcho) is only available for ModelArk (Byteplus) and Custom LLM.",
                14,
                WHITE,
                false,
            )
        message.setPadding(dp(12f), dp(10f), dp(12f), dp(10f))
        val width = minOf(dp(360f), resources.displayMetrics.widthPixels - dp(32f), anchor.width)
        message.measure(
            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED),
        )
        val popup = PopupWindow(message, width, -2, true)
        popup.setBackgroundDrawable(shape(Color.rgb(31, 35, 42), 4))
        popup.elevation = dp(8f).toFloat()
        popup.isOutsideTouchable = true
        popup.showAsDropDown(
            anchor,
            anchor.width - width,
            -anchor.height - message.measuredHeight - dp(8f),
            Gravity.LEFT,
        )
    }

    fun showCharacterConfig() {
        if (restoreConfigurationPage("characterConfig")) return
        base("characterConfig")
        val page =
            pageWithHeader(
                "Character configuration",
                "Confirm",
                { showSettings() },
                { showSettings() },
            )
        val body = scrollBody(page)
        gap(body, 28)
        val options = card(body)
        val voiceRow =
            settingRow(options, "TTS · VoiceType", draft.voiceType, true, { models.editVoiceType() })
        bindSettingValue(voiceRow) { draft.voiceType }
        separator(options)
        val llmRow =
            settingRow(
                options,
                "LLM · Model",
                if (("Custom" == draft.llmModel && !draft.llmCustomModelName.isEmpty()))
                    "Custom · " + draft.llmCustomModelName
                else draft.llmModel,
                true,
                { models.showLlmModelSelection(models.llmGroup(draft.llmModel)) },
            )
        bindSettingValue(llmRow) {
            if (draft.llmModel == "Custom" && draft.llmCustomModelName.isNotEmpty())
                "Custom · " + draft.llmCustomModelName
            else draft.llmModel
        }
        separator(options)
        val asrRow =
            settingRow(
                options,
                "ASR · Model",
                models.asrGroup(draft.asrModel),
                true,
                { models.showAsrModelSelection(models.asrGroup(draft.asrModel)) },
            )
        bindSettingValue(asrRow) { models.asrGroup(draft.asrModel) }
        separator(options)
        val avatarRow =
            settingRow(options, "Avatar Role", draft.avatarRole, true, { models.showAvatarSelection() })
        bindSettingValue(avatarRow) { draft.avatarRole }
        gap(body, 25)
        inlineEditBox(
            body,
            "Prompt",
            draft.prompt,
            { value -> draft.prompt = value },
            { draft.prompt },
        )
        gap(body, 25)
        inlineEditBox(
            body,
            "Welcome speech",
            draft.welcome,
            { value -> draft.welcome = value },
            { draft.welcome },
        )
        gap(body, 25)
    }

    fun showCharacterSheet(fromSettings: Boolean) {
        val dialog = Dialog(activity)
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
        val title = text("AI Character selection", 18, WHITE, true)
        title!!.setGravity(Gravity.CENTER)
        header.addView(title, LinearLayout.LayoutParams(0, -1, 1f))
        val close = text("×", 30, WHITE, false)
        close!!.setGravity(Gravity.CENTER)
        header.addView(close, LinearLayout.LayoutParams(dp(44f), -1))
        close!!.setOnClickListener({ v -> dialog.dismiss() })

        gap(sheet, 12)
        val tabs = LinearLayout(activity)
        tabs.setBackground(shape(-0xf0f0eb, 30))
        sheet!!.addView(tabs)
        gap(sheet, 20)
        val scroll = ScrollView(activity)
        scroll.setVerticalScrollBarEnabled(false)
        sheet!!.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1f))
        val items = column()
        scroll.addView(items)
        populateCharacterSheet(
            dialog,
            tabs,
            items,
            if (fromSettings) draft.otherLanguages
            else AppSettings.isOtherLanguage(settings.character),
            fromSettings,
        )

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

    private fun populateCharacterSheet(
        dialog: Dialog?,
        tabs: LinearLayout?,
        items: LinearLayout?,
        other: Boolean,
        fromSettings: Boolean,
    ) {
        tabs!!.removeAllViews()
        items!!.removeAllViews()
        tab(
            tabs,
            "Chinese / English",
            !other,
            { populateCharacterSheet(dialog, tabs, items, false, fromSettings) },
        )
        tab(
            tabs,
            "Other Languages / Dialects",
            other,
            { populateCharacterSheet(dialog, tabs, items, true, fromSettings) },
        )
        val order =
            if (other) OTHER_LANGUAGE_ORDER
            else if (fromSettings) intArrayOf(0, 1, 2, 4, 5, 6)
            else HOME_CHARACTER_ORDER
        for (index in order!!) {
            val selectedIndex = index
            val selected = (if (fromSettings) draft.character else settings.character) == index
            val row = LinearLayout(activity)
            row.setGravity(Gravity.CENTER_VERTICAL)
            row.setPadding(dp(14f), dp(12f), dp(14f), dp(12f))
            val background = shape(if (selected) -0xd6ddc8 else PANEL, 16)
            background!!.setStroke(dp(1f), if (selected) -0x648701 else -0xa9aea2)
            row.setBackground(background)
            val rowParams = LinearLayout.LayoutParams(-1, dp(86f))
            rowParams.bottomMargin = dp(10f)
            items!!.addView(row, rowParams)
            row.addView(avatar(AVATARS[index], 52, selected))
            val labels = column()
            val labelParams = LinearLayout.LayoutParams(0, -2, 1f)
            labelParams.leftMargin = dp(14f)
            row.addView(labels, labelParams)
            labels!!.addView(text(NAMES[index], 16, WHITE, true))
            gap(labels, 4)
            labels!!.addView(text(DESCRIPTIONS[index], 12, MUTED, false))
            row.setOnClickListener({ v ->
                dialog!!.dismiss()
                if (fromSettings) {
                    selectSettingsCharacter(selectedIndex)
                } else {
                    settings.selectCharacter(selectedIndex)
                    settings.save(activity)
                    navigation.showHome()
                }
            })
        }
    }

    private fun showMcpEditor() {
        base("mcp")
        val old = if (editingMcp < 0) null else draft.mcp.optJSONObject(editingMcp)
        val page =
            pageWithHeader(
                if (editingMcp < 0) "Add MCP" else "Edit MCP",
                "Confirm",
                { showSettings() },
                { saveMcp() },
            )
        val body = scrollBody(page)
        gap(body, 28)
        heading(body, "Name")
        val name = field(if (old == null) "" else old!!.optString("name"), "Please enter a name")
        body!!.addView(name, LinearLayout.LayoutParams(-1, dp(58f)))
        gap(body, 22)
        heading(body, "URL")
        val url = field(if (old == null) "" else old!!.optString("url"), "https://example.com/sse")
        body!!.addView(url, LinearLayout.LayoutParams(-1, dp(58f)))
        name!!.setTag(url)
        root!!.setTag(name)
        if (editingMcp >= 0) {
            gap(body, 20)
            val delete = text("Delete MCP", 14, -0x7c7d, false)
            body!!.addView(delete)
            delete!!.setOnClickListener({ v ->
                val updated = JSONArray()
                for (i in 0 until draft.mcp.length()) {
                    if (i != editingMcp) updated.put(draft.mcp.opt(i))
                }
                draft.mcp = updated
                showSettings()
            })
        }
    }

    private fun saveMcp() {
        val name = root!!.getTag() as EditText?
        val url = name!!.getTag() as EditText?
        val nameValue = name!!.getText().toString().trim({ it <= ' ' })
        val urlValue = url!!.getText().toString().trim({ it <= ' ' })
        if (
            nameValue!!.isEmpty() ||
                !(urlValue!!.startsWith("https://") || urlValue!!.startsWith("http://"))
        ) {
            toast("请填写名称和 HTTP(S) URL")
            return
        }
        try {
            val item = JSONObject().put("name", nameValue).put("url", urlValue)
            if (editingMcp < 0) draft.mcp.put(item) else draft.mcp.put(editingMcp, item)
            showSettings()
        } catch (exception: Exception) {
            toast("保存 MCP 失败")
        }
    }

}
