package com.byteplus.voicechatdemo.ui

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.app.Activity
import android.app.AlertDialog
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.PopupWindow
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast
import com.byteplus.voicechatdemo.Navigation
import com.byteplus.voicechatdemo.R
import com.byteplus.voicechatdemo.UiState
import com.byteplus.voicechatdemo.config.AppSettings

// Shared view builders keep the existing dimensions, styles and bindings.
internal open class ScreenUi(
    protected val activity: Activity,
    protected val state: UiState,
    protected val navigation: Navigation,
) {
    protected val settings get() = state.settings
    protected var draft: AppSettings
        get() = state.draft
        set(value) { state.draft = value }
    protected val root get() = state.root
    protected val callRoot get() = state.callRoot
    protected val screen get() = state.screen
    protected val configurationPages get() = state.configurationPages
    protected val configurationBindings get() = state.configurationBindings
    protected val resources get() = activity.resources

    protected fun dp(value: Float): Int {
        return Math.round(value * activity.getResources().getDisplayMetrics().density)
    }

    protected fun shape(color: Int, radius: Int): GradientDrawable {
        val drawable = GradientDrawable()
        drawable.setColor(color)
        drawable.setCornerRadius(dp(radius.toFloat()).toFloat())
        return drawable
    }

    protected fun text(value: String?, size: Int, color: Int, bold: Boolean): TextView {
        val view = TextView(activity)
        view.setText(value)
        view.setTextSize(size.toFloat())
        view.setTextColor(color)
        if (bold) view.setTypeface(Typeface.DEFAULT, Typeface.BOLD)
        return view
    }

    protected fun column(): LinearLayout {
        val layout = LinearLayout(activity)
        layout.setOrientation(LinearLayout.VERTICAL)
        return layout
    }

    protected fun gap(parent: LinearLayout?, height: Int) {
        parent!!.addView(View(activity), LinearLayout.LayoutParams(1, dp(height.toFloat())))
    }

    protected fun separator(parent: LinearLayout?) {
        val line = View(activity)
        line.setBackgroundColor(Color.rgb(53, 51, 62))
        parent!!.addView(line, LinearLayout.LayoutParams(-1, dp(1f)))
    }

    protected fun card(parent: LinearLayout?): LinearLayout {
        val card = column()
        val background = shape(PANEL, 19)
        background!!.setStroke(dp(1f), Color.rgb(62, 59, 71))
        card!!.setBackground(background)
        card!!.setPadding(dp(14f), dp(4f), dp(14f), dp(4f))
        parent!!.addView(card, LinearLayout.LayoutParams(-1, -2))
        return card
    }

    protected fun heading(parent: LinearLayout?, label: String?): TextView {
        val title = text(label, 12, MUTED, false)
        parent!!.addView(title)
        gap(parent, 10)
        return title
    }

    protected fun image(resource: Int, width: Int, height: Int): ImageView {
        val view = ImageView(activity)
        view.setImageResource(resource)
        view.setScaleType(ImageView.ScaleType.CENTER_CROP)
        view.setLayoutParams(LinearLayout.LayoutParams(dp(width.toFloat()), dp(height.toFloat())))
        return view
    }

    protected fun avatar(resource: Int, size: Int, selected: Boolean): ImageView {
        val view = image(resource, size, size)
        styleAvatar(view, size, selected)
        return view
    }

    protected fun styleAvatar(view: ImageView, size: Int, selected: Boolean) {
        val outline = shape(if (selected) PURPLE else Color.rgb(40, 36, 51), size)
        outline!!.setStroke(
            dp((if (selected) 3 else 1).toFloat()),
            if (selected) WHITE else Color.rgb(176, 166, 191),
        )
        view!!.setBackground(outline)
        view!!.setClipToOutline(true)
        view!!.setPadding(
            dp((if (selected) 4 else 2).toFloat()),
            dp((if (selected) 4 else 2).toFloat()),
            dp((if (selected) 4 else 2).toFloat()),
            dp((if (selected) 4 else 2).toFloat()),
        )
        val ring = shape(Color.TRANSPARENT, size)
        ring!!.setStroke(
            dp((if (selected) 3 else 1).toFloat()),
            if (selected) WHITE else Color.rgb(176, 166, 191),
        )
        view!!.setForeground(ring)
        view.setElevation(if (selected) dp(4f).toFloat() else 0f)
    }

    protected fun base(destination: String) {
        state.screen = destination
        root!!.removeAllViews()
        root!!.setBackgroundColor(Color.rgb(16, 17, 28))
    }

    protected fun clearConfigurationPages() {
        configurationPages.clear()
        configurationBindings.clear()
    }

    protected fun bindConfigurationView(update: () -> Unit) {
        configurationBindings.getOrPut(screen) { mutableListOf() }.add(update)
        update()
    }

    protected fun bindSettingValue(row: LinearLayout, value: () -> String) {
        bindConfigurationView {
            val selected = row.getChildAt(1) as TextView
            val current = value()
            if (selected.text.toString() != current) selected.text = current
        }
    }

    protected fun refreshConfigurationViews() {
        configurationBindings.values.flatMap { it.toList() }.forEach { it() }
    }

    protected fun pageWithHeader(
        title: String?,
        action: String?,
        back: Runnable?,
        confirm: Runnable?,
    ): LinearLayout {
        val page = column()
        root!!.addView(page, FrameLayout.LayoutParams(-1, -1))
        if (screen == "settings" || screen == "characterConfig") configurationPages[screen] = page
        val bar = LinearLayout(activity)
        bar.setGravity(Gravity.CENTER_VERTICAL)
        bar.setPadding(dp(19f), dp(12f), dp(19f), dp(10f))
        page!!.addView(bar, LinearLayout.LayoutParams(-1, dp(65f)))
        val backView = text("‹", 36, WHITE, false)
        backView!!.setGravity(Gravity.CENTER_VERTICAL)
        bar.addView(backView, LinearLayout.LayoutParams(dp(46f), -1))
        backView!!.setOnClickListener({ v -> back!!.run() })
        val label = text(title, 18, WHITE, true)
        label!!.setGravity(Gravity.CENTER)
        bar.addView(label, LinearLayout.LayoutParams(0, -1, 1f))
        val confirmView = text(action, 13, WHITE, false)
        confirmView!!.setGravity(Gravity.CENTER or Gravity.RIGHT)
        bar.addView(confirmView, LinearLayout.LayoutParams(dp(68f), -1))
        confirmView!!.setOnClickListener({ v -> confirm!!.run() })
        return page
    }

    protected fun scrollBody(page: LinearLayout?): LinearLayout {
        val scroll = ScrollView(activity)
        scroll.setFillViewport(false)
        scroll.setVerticalScrollBarEnabled(false)
        page!!.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1f))
        val body = column()
        body!!.setPadding(dp(20f), 0, dp(20f), 0)
        scroll.addView(body)
        return body
    }

    protected fun tab(
        parent: LinearLayout?,
        label: String?,
        selected: Boolean,
        action: Runnable?,
    ): TextView {
        val button = text(label, 11, if (selected) WHITE else MUTED, selected)
        button!!.setGravity(Gravity.CENTER)
        if (selected) button!!.setBackground(shape(-0xb6bab1, 25))
        val params = LinearLayout.LayoutParams(0, dp(35f), 1f)
        params.setMargins(dp(3f), dp(3f), dp(3f), dp(3f))
        parent!!.addView(button, params)
        button!!.setOnClickListener({ v -> action!!.run() })
        return button
    }

    protected fun settingRow(
        parent: LinearLayout?,
        label: String?,
        value: String?,
        action: Runnable?,
    ): LinearLayout {
        return settingRow(parent, label, value, false, action)
    }

    protected fun settingRow(
        parent: LinearLayout?,
        label: String?,
        value: String?,
        arrow: Boolean,
        action: Runnable?,
    ): LinearLayout {
        return settingRow(parent, label, value, if (arrow) "›" else null, action)
    }

    protected fun settingRow(
        parent: LinearLayout?,
        label: String?,
        value: String?,
        arrow: String?,
        action: Runnable?,
    ): LinearLayout {
        val row = LinearLayout(activity)
        row.setGravity(Gravity.CENTER_VERTICAL)
        parent!!.addView(row, LinearLayout.LayoutParams(-1, dp(56f)))
        val name = text(label, 14, WHITE, false)
        row.addView(name, LinearLayout.LayoutParams(0, -2, 1f))
        val selected = text(value, 12, MUTED, false)
        selected!!.setGravity(Gravity.RIGHT)
        selected!!.setSingleLine()
        selected!!.setEllipsize(android.text.TextUtils.TruncateAt.END)
        row.addView(selected, LinearLayout.LayoutParams(0, -2, 1f))
        if (arrow != null) {
            if (arrow!!.contains("\n")) {
                val chevrons =
                    object : View(activity) {
                        private val paint: Paint = Paint(Paint.ANTI_ALIAS_FLAG)
                        private val path: Path = Path()

                        protected override fun onDraw(canvas: Canvas) {
                            super.onDraw(canvas)
                            paint.setColor(WHITE)
                            paint.setStyle(Paint.Style.STROKE)
                            paint.setStrokeWidth(dp(1.5f).toFloat())
                            paint.setStrokeCap(Paint.Cap.ROUND)
                            paint.setStrokeJoin(Paint.Join.ROUND)
                            val right = (getWidth() - dp(1f)).toFloat()
                            val left = right - dp(10f)
                            val middle = (left + right) / 2
                            val centerY = getHeight() / 2f
                            path.reset()
                            path.moveTo(left, centerY - dp(4f))
                            path.lineTo(middle, centerY - dp(8f))
                            path.lineTo(right, centerY - dp(4f))
                            path.moveTo(left, centerY + dp(4f))
                            path.lineTo(middle, centerY + dp(8f))
                            path.lineTo(right, centerY + dp(4f))
                            canvas!!.drawPath(path, paint)
                        }
                    }
                row.addView(chevrons, LinearLayout.LayoutParams(dp(22f), -1))
            } else {
                val chevron = text(arrow, 23, WHITE, false)
                chevron!!.setGravity(Gravity.RIGHT or Gravity.CENTER_VERTICAL)
                row.addView(chevron, LinearLayout.LayoutParams(dp(22f), -1))
            }
        }
        row.setOnClickListener({ v -> action!!.run() })
        return row
    }

    protected fun showDropdown(
        anchor: View?,
        choices: Array<String>?,
        selected: Int,
        action: Select?,
    ) {
        val options = column()
        options!!.setPadding(dp(8f), dp(10f), dp(8f), dp(10f))
        val background = shape(-0xdfe5e6, 20)
        background!!.setStroke(dp(1f), -0xaaafa8)
        options!!.setBackground(background)
        val popup =
            PopupWindow(
                options,
                Math.min(dp(300f), activity.getResources().getDisplayMetrics().widthPixels - dp(80f)),
                -2,
                true,
            )
        popup.setBackgroundDrawable(shape(-0xdfe5e6, 20))
        popup.setElevation(dp(12f).toFloat())
        popup.setOutsideTouchable(true)
        for (index in choices!!.indices) {
            val choice = index
            val option =
                text(
                    choices!![index],
                    16,
                    if (index == selected) WHITE else MUTED,
                    index == selected,
                )
            option!!.setGravity(Gravity.CENTER_VERTICAL)
            option!!.setPadding(dp(17f), 0, 0, 0)
            options!!.addView(option, LinearLayout.LayoutParams(-1, dp(48f)))
            option!!.setOnClickListener({ v ->
                popup.dismiss()
                action!!.picked(choice)
            })
        }
        popup.showAsDropDown(anchor, 0, dp(8f), Gravity.RIGHT)
    }

    protected fun interface Toggle {
        fun changed(checked: Boolean)
    }

    protected fun interface Edit {
        fun changed(value: String)
    }

    protected fun interface Select {
        fun picked(index: Int)
    }

    protected fun switchRow(
        parent: LinearLayout?,
        label: String?,
        detail: String?,
        checked: () -> Boolean,
        action: Toggle?,
    ) {
        val row = LinearLayout(activity)
        row.setGravity(Gravity.CENTER_VERTICAL)
        parent!!.addView(
            row,
            LinearLayout.LayoutParams(-1, dp((if (detail!!.isEmpty()) 54 else 66).toFloat())),
        )
        val labels = column()
        row.addView(labels, LinearLayout.LayoutParams(0, -2, 1f))
        labels!!.addView(text(label, 14, WHITE, false))
        if (!detail!!.isEmpty()) {
            gap(labels, 3)
            labels!!.addView(text(detail, 11, MUTED, false))
        }
        val toggle = Switch(activity)
        toggle.setChecked(checked())
        row.addView(toggle)
        toggle.setOnCheckedChangeListener { button, enabled ->
            action!!.changed(enabled)
            val accepted = checked()
            if (button.isChecked != accepted) button.isChecked = accepted
        }
        bindConfigurationView { toggle.isChecked = checked() }
    }

    protected fun editBox(
        parent: LinearLayout?,
        label: String?,
        value: String?,
        action: Edit?,
        currentValue: () -> String,
    ) {
        heading(parent, label)
        val box = text(value, 14, WHITE, false)
        box!!.setMinHeight(dp(80f))
        box!!.setPadding(dp(15f), dp(15f), dp(15f), dp(15f))
        box!!.setBackground(shape(PANEL, 14))
        parent!!.addView(box, LinearLayout.LayoutParams(-1, -2))
        box!!.setOnClickListener({ v -> editText(label, box.text.toString(), action) })
        bindConfigurationView {
            val current = currentValue()
            if (box.text.toString() != current) box.text = current
        }
    }

    protected fun inlineEditBox(
        parent: LinearLayout?,
        label: String?,
        value: String?,
        action: Edit?,
        currentValue: () -> String,
    ) {
        heading(parent, label)
        val input = EditText(activity)
        input.setInputType(InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE)
        input.setText(value)
        input.setTextColor(WHITE)
        input.setTextSize(14f)
        input.setGravity(Gravity.TOP)
        input.setMinLines(3)
        input.setPadding(dp(15f), dp(15f), dp(15f), dp(15f))
        input.setBackground(shape(PANEL, 14))
        parent!!.addView(input, LinearLayout.LayoutParams(-1, -2))
        input.addTextChangedListener(
            object : TextWatcher {
                public override fun beforeTextChanged(
                    text: CharSequence?,
                    start: Int,
                    count: Int,
                    after: Int,
                ) {}

                public override fun onTextChanged(
                    text: CharSequence?,
                    start: Int,
                    before: Int,
                    count: Int,
                ) {}

                public override fun afterTextChanged(text: Editable?) {
                    action!!.changed(text!!.toString())
                }
            }
        )
        bindConfigurationView {
            val current = currentValue()
            if (input.text.toString() != current) input.setText(current)
        }
    }

    protected fun editText(label: String?, initial: String?, action: Edit?) {
        val input = EditText(activity)
        input.setText(initial)
        input.setMinLines(2)
        AlertDialog.Builder(activity)
            .setTitle(label)!!
            .setView(input)!!
            .setPositiveButton(
                "Confirm",
                { dialog, which ->
                    action!!.changed(input.getText().toString().trim({ it <= ' ' }))
                    refreshConfigurationViews()
                },
            )!!
            .setNegativeButton("Cancel", null)!!
            .show()
    }

    protected fun field(value: String?, hint: String?): EditText {
        val input = EditText(activity)
        input.setText(value)
        input.setHint(hint)
        input.setTextColor(WHITE)
        input.setHintTextColor(MUTED)
        input.setSingleLine(true)
        input.setTextSize(14f)
        input.setPadding(dp(16f), 0, dp(16f), 0)
        input.setBackground(shape(PANEL, 25))
        return input
    }

    protected fun toast(message: String?) {
        Toast.makeText(activity, message, Toast.LENGTH_LONG)!!.show()
    }

    protected fun interface ActiveState {
        fun active(): Boolean
    }

    protected fun control(parent: LinearLayout?, kind: Int, state: ActiveState?): View {
        val labels = arrayOf<String>("Microphone", "Screen sharing", "Camera", "Hang up")
        val icons =
            intArrayOf(
                R.drawable.dp_microphone,
                R.drawable.dp_screen_share,
                R.drawable.dp_camera,
                R.drawable.dp_close_conversation,
            )
        val inactiveIcons =
            intArrayOf(
                R.drawable.dp_microphone_close,
                R.drawable.dp_screen_share_close,
                R.drawable.dp_camera_close,
            )
        val icon = BitmapFactory.decodeResource(activity.getResources(), icons!![kind])
        val offIcon =
            if (kind == 3) icon
            else BitmapFactory.decodeResource(activity.getResources(), inactiveIcons!![kind])
        val button =
            object : View(activity) {
                private val paint: Paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

                protected override fun onDraw(canvas: Canvas) {
                    super.onDraw(canvas)
                    canvas!!.save()
                    canvas!!.scale(
                        getWidth().toFloat() / icon!!.getWidth(),
                        getHeight().toFloat() / icon!!.getHeight(),
                    )
                    canvas!!.drawBitmap(if (state!!.active()) icon else offIcon, 0f, 0f, paint)
                    canvas!!.restore()
                }
            }
        button.setContentDescription(labels!![kind])
        val size = Math.min(dp(66f), (activity.getResources().getDisplayMetrics().widthPixels - dp(70f)) / 4)
        val params = LinearLayout.LayoutParams(size, size)
        params.setMargins(dp(5f), 0, dp(5f), 0)
        parent!!.addView(button, params)
        return button
    }

    companion object {
        internal val WHITE: Int = Color.WHITE
        internal val MUTED: Int = Color.rgb(157, 153, 168)
        internal val PANEL: Int = Color.rgb(24, 23, 31)
        internal val PURPLE: Int = Color.rgb(110, 76, 249)
        internal val NAMES: Array<String> =
            arrayOf<String>(
                "AI Assistant",
                "AI Tutor",
                "Screen Recognition",
                "Korean Helper",
                "AI companion",
                "AI customer service",
                "Customize",
                "Cantonese Helper",
                "Japanese Helper",
                "Vietnamese Helper",
                "Indonesian Helper",
                "Hindi Helper",
                "Thai Helper",
                "Arabic Helper",
                "Spanish Helper",
                "Portuguese Helper",
                "French Helper",
                "German Helper",
                "Italian Helper",
                "Russian Helper",
            )
        internal val DESCRIPTIONS: Array<String> =
            arrayOf<String>(
                "Everyday answers and practical help.",
                "A patient language coach for confident speaking.",
                "Visual understanding for shared screens.",
                "Korean Conversational Helper",
                "Your personal AI companion",
                "Your personal AI customer service",
                "Build your own AI character",
                "Cantonese Conversational Helper",
                "Japanese Conversational Helper",
                "Vietnamese Conversational Helper",
                "Indonesian Conversational Helper",
                "Hindi Conversational Helper",
                "Thai Conversational Helper",
                "Arabic Conversational Helper",
                "Spanish Conversational Helper",
                "Portuguese Conversational Helper",
                "French Conversational Helper",
                "German Conversational Helper",
                "Italian Conversational Helper",
                "Russian Conversational Helper",
            )
        internal val AVATARS: IntArray =
            intArrayOf(
                R.drawable.cascade_agent_pearl,
                R.drawable.cascade_agent_sophie,
                R.drawable.cascade_agent_quentin,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_nadia,
                R.drawable.cascade_agent_mabel,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
                R.drawable.cascade_agent_customize_other_language,
            )
        internal val OTHER_LANGUAGE_ORDER: IntArray =
            intArrayOf(7, 8, 3, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19)
        internal val HOME_CHARACTER_ORDER: IntArray =
            intArrayOf(0, 1, 2, 4, 5)
        internal val END_TO_END_NAME: String = "AI Assistant"
        internal val END_TO_END_DESCRIPTION: String = "Low-delay end-to-end assistant."
    }
}

internal class HomeScreen(
    activity: Activity,
    state: UiState,
    navigation: Navigation,
) : ScreenUi(activity, state, navigation) {
    private var homeSwipeHintShown = false

    fun showHome() {
        clearConfigurationPages()
        base("home")
        val backdrop = ImageView(activity)
        val nextBackdrop = ImageView(activity)
        val characterName =
            text(
                if (settings.realtime) END_TO_END_NAME else NAMES[settings.character],
                25,
                WHITE,
                true,
            )
        val characterDescription =
            text(
                if (settings.realtime) END_TO_END_DESCRIPTION else DESCRIPTIONS[settings.character],
                14,
                -0x21251a,
                false,
            )
        val dismissHint = arrayOfNulls<Runnable?>(1)
        val content =
            object : FrameLayout(activity) {
                private var startX: Float = 0.toFloat()
                private var startY: Float = 0.toFloat()
                private var progress: Float = 0.toFloat()
                private var direction: Int = 0
                private var nextCharacter: Int = -1
                private var dragging: Boolean = false
                private var settling: Boolean = false

                private fun setProgress(value: Float) {
                    progress = Math.max(0f, Math.min(1f, value))
                    backdrop.setTranslationX(
                        (-direction).toFloat() * getWidth().toFloat() * progress
                    )
                    nextBackdrop.setTranslationX(
                        direction.toFloat() * getWidth().toFloat() * (1f - progress)
                    )
                    val showNext = progress > .5f
                    val visibleCharacter = if (showNext) nextCharacter else settings.character
                    if (characterName!!.getText().toString() != NAMES[visibleCharacter]) {
                        characterName!!.setText(NAMES[visibleCharacter])
                        characterDescription!!.setText(DESCRIPTIONS[visibleCharacter])
                    }
                    characterName!!.setAlpha(Math.abs(1f - 2f * progress))
                    characterDescription!!.setAlpha(Math.abs(1f - 2f * progress))
                }

                public override fun dispatchTouchEvent(event: MotionEvent?): Boolean {
                    if (!settings.realtime) {
                        if (settling) return true
                        if (event!!.getActionMasked() == MotionEvent.ACTION_DOWN) {
                            if (dismissHint[0] != null) {
                                dismissHint[0]!!.run()
                                dismissHint[0] = null
                            }
                            startX = event!!.getX()
                            startY = event!!.getY()
                        } else if (event!!.getActionMasked() == MotionEvent.ACTION_MOVE) {
                            val dx = event!!.getX() - startX
                            val dy = event!!.getY() - startY
                            if (
                                (!dragging &&
                                    Math.abs(dx) > dp(12f) &&
                                    Math.abs(dx) > Math.abs(dy) * 1.5f)
                            ) {
                                direction = if (dx < 0) 1 else -1
                                nextCharacter = adjacentHomeCharacter(direction)
                                if (nextCharacter < 0) return super.dispatchTouchEvent(event)
                                nextBackdrop.setImageResource(AVATARS[nextCharacter])
                                nextBackdrop.setScaleType(ImageView.ScaleType.CENTER_CROP)
                                nextBackdrop.setAlpha(1f)
                                dragging = true
                                val cancel = MotionEvent.obtain(event)
                                cancel!!.setAction(MotionEvent.ACTION_CANCEL)
                                super.dispatchTouchEvent(cancel)
                                cancel!!.recycle()
                            }
                            if (dragging) {
                                setProgress(-dx * direction / getWidth())
                                return true
                            }
                        } else if (
                            (dragging &&
                                ((event!!.getActionMasked() == MotionEvent.ACTION_UP ||
                                    event!!.getActionMasked() == MotionEvent.ACTION_CANCEL)))
                        ) {
                            val complete =
                                (event!!.getActionMasked() == MotionEvent.ACTION_UP &&
                                    -((event!!.getX() - startX) * direction) > dp(64f))
                            settling = true
                            val animation =
                                ValueAnimator.ofFloat(progress, if (complete) 1f else 0f)
                            animation!!.setDuration(200)
                            animation!!.addUpdateListener({ a ->
                                setProgress(a!!.getAnimatedValue() as Float)
                            })
                            animation!!.addListener(
                                object : AnimatorListenerAdapter() {
                                    public override fun onAnimationEnd(animator: Animator) {
                                        if (complete) swipeHomeCharacter(direction)
                                        else settling = false
                                    }
                                }
                            )
                            animation!!.start()
                            dragging = false
                            return true
                        }
                    }
                    return super.dispatchTouchEvent(event)
                }
            }
        content.setClickable(true)
        root!!.addView(content, FrameLayout.LayoutParams(-1, -1))

        backdrop.setImageResource(
            if (settings.realtime) R.drawable.end_to_end_agent_one else AVATARS[settings.character]
        )
        backdrop.setScaleType(ImageView.ScaleType.CENTER_CROP)
        content.addView(backdrop, FrameLayout.LayoutParams(-1, -1))
        nextBackdrop.setAlpha(0f)
        content.addView(nextBackdrop, FrameLayout.LayoutParams(-1, -1))
        val fade = View(activity)
        fade.setBackground(
            GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(0x20000000, 0x30000000, 0x66000000, -0x4d000000, -0x1a000000, -0x1000000),
            )
        )
        content.addView(fade, FrameLayout.LayoutParams(-1, -1))

        val gear = text("⚙", 25, WHITE, false)
        gear!!.setGravity(Gravity.CENTER)
        gear!!.setBackground(shape(0x660F1018, 30))
        val gearParams = FrameLayout.LayoutParams(dp(44f), dp(44f), Gravity.TOP or Gravity.RIGHT)
        gearParams.setMargins(0, dp(16f), dp(20f), 0)
        content.addView(gear, gearParams)
        gear!!.setOnClickListener({ v ->
            draft = settings.copy()
            navigation.showSettings()
        })

        val bottom = column()
        bottom!!.setPadding(dp(24f), 0, dp(24f), dp(26f))
        val bottomParams = FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM)
        content.addView(bottom, bottomParams)
        val title = text("BytePlus RTC\nConversational AI", 34, WHITE, true)
        title!!.setLetterSpacing(-.035f)
        title!!.setLineSpacing(0f, .97f)
        bottom!!.addView(title)
        gap(bottom, 25)

        val portraits = LinearLayout(activity)
        portraits.setGravity(Gravity.CENTER_VERTICAL)
        bottom!!.addView(portraits)
        val featuredCharacters =
            if (settings.realtime) intArrayOf(0)
            else {
                val start =
                    (HOME_CHARACTER_ORDER.indexOf(settings.character) - 2)
                        .coerceIn(0, HOME_CHARACTER_ORDER.size - 5)
                HOME_CHARACTER_ORDER.copyOfRange(start, start + 5)
            }
        for (position in featuredCharacters.indices) {
            val selectedIndex = featuredCharacters[position]
            val portrait =
                avatar(
                    if (settings.realtime) R.drawable.end_to_end_agent_one
                    else AVATARS[selectedIndex],
                    51,
                    !settings.realtime && settings.character == selectedIndex,
                )
            val portraitParams = LinearLayout.LayoutParams(dp(51f), dp(51f))
            if (position > 0) portraitParams.leftMargin = -dp(7f)
            portraits.addView(portrait, portraitParams)
            if (!settings.realtime)
                portrait!!.setOnClickListener({ v ->
                    settings.selectCharacter(selectedIndex)
                    settings.save(activity)
                    showHome()
                })
        }
        if (!settings.realtime) {
            val all = text("All", 15, WHITE, true)
            all!!.setGravity(Gravity.CENTER)
            val allBackground = shape(-0x66e5e7df, 40)
            allBackground!!.setStroke(dp(1f), Color.LTGRAY)
            all!!.setBackground(allBackground)
            val allParams = LinearLayout.LayoutParams(dp(51f), dp(51f))
            allParams.leftMargin = -dp(7f)
            portraits.addView(all, allParams)
            all!!.setOnClickListener({ v -> navigation.showCharacterSheet(false) })
        }
        gap(bottom, 17)
        bottom!!.addView(characterName)
        gap(bottom, 3)
        bottom!!.addView(characterDescription)
        gap(bottom, 35)
        val call = text("Call Now", 19, WHITE, true)
        call!!.setGravity(Gravity.CENTER)
        call!!.setBackground(shape(PURPLE, 42))
        bottom!!.addView(call, LinearLayout.LayoutParams(-1, dp(62f)))
        call!!.setOnClickListener({ v -> navigation.beginCall() })
        if (
            !settings.realtime &&
                !homeSwipeHintShown &&
                HOME_CHARACTER_ORDER.contains(settings.character)
        ) {
            homeSwipeHintShown = true
            dismissHint[0] = showHomeSwipeHint(content, backdrop, nextBackdrop)
        }
    }

    private fun showHomeSwipeHint(
        content: FrameLayout?,
        backdrop: ImageView?,
        nextBackdrop: ImageView?,
    ): Runnable? {
        val direction = if (adjacentHomeCharacter(1) >= 0) 1 else -1
        val next = adjacentHomeCharacter(direction)
        nextBackdrop!!.setImageResource(AVATARS[next])
        nextBackdrop!!.setScaleType(ImageView.ScaleType.CENTER_CROP)
        nextBackdrop!!.setAlpha(0f)
        val hand =
            object : View(activity) {
                private val paint: Paint = Paint(Paint.ANTI_ALIAS_FLAG)
                private val outline: Path = Path()

                protected override fun onDraw(canvas: Canvas) {
                    canvas!!.save()
                    canvas!!.scale(getWidth() / 80f, getHeight() / 80f)
                    paint.setColor(-0x77392801)
                    paint.setStyle(Paint.Style.STROKE)
                    paint.setStrokeWidth(1.5f)
                    canvas!!.drawCircle(40f, 22f, 17f, paint)
                    outline.reset()
                    outline.moveTo(23f, 51f)
                    outline.cubicTo(17f, 44f, 13f, 49f, 17f, 55f)
                    outline.lineTo(28f, 73f)
                    outline.quadTo(31f, 77f, 37f, 77f)
                    outline.lineTo(49f, 77f)
                    outline.quadTo(60f, 76f, 62f, 64f)
                    outline.lineTo(64f, 50f)
                    outline.quadTo(65f, 45f, 60f, 44f)
                    outline.quadTo(57f, 44f, 55f, 47f)
                    outline.quadTo(52f, 42f, 49f, 43f)
                    outline.quadTo(47f, 43f, 46f, 46f)
                    outline.lineTo(46f, 22f)
                    outline.quadTo(46f, 16f, 41f, 16f)
                    outline.quadTo(36f, 16f, 36f, 22f)
                    outline.lineTo(36f, 55f)
                    outline.lineTo(29f, 49f)
                    outline.quadTo(25f, 46f, 23f, 51f)
                    outline.close()
                    paint.setColor(WHITE)
                    paint.setStyle(Paint.Style.FILL)
                    canvas!!.drawPath(outline, paint)
                    canvas!!.restore()
                }
            }
        val handParams =
            FrameLayout.LayoutParams(dp(38f), dp(38f), Gravity.RIGHT or Gravity.CENTER_VERTICAL)
        handParams.rightMargin = dp(20f)
        handParams.topMargin = dp(24f)
        content!!.addView(hand, handParams)

        val motion = ValueAnimator.ofFloat(0f, 1f, 0f)
        motion!!.setDuration(1800)
        motion!!.setRepeatCount(2)
        motion!!.addUpdateListener({ a ->
            val offset =
                (-direction).toFloat() * dp(28f).toFloat() * a!!.getAnimatedValue() as Float
            hand.setTranslationX(offset)
            backdrop!!.setTranslationX(offset * .75f)
            nextBackdrop!!.setTranslationX(
                direction * content!!.getWidth() + backdrop!!.getTranslationX()
            )
        })
        hand.addOnAttachStateChangeListener(
            object : View.OnAttachStateChangeListener {
                public override fun onViewAttachedToWindow(view: View) {}

                public override fun onViewDetachedFromWindow(view: View) {
                    motion!!.cancel()
                }
            }
        )
        hand.post({
            if (hand.getParent() !== content) return@post
            nextBackdrop!!.setTranslationX((direction * content!!.getWidth()).toFloat())
            nextBackdrop!!.setAlpha(1f)
            motion!!.start()
        })
        hand.postDelayed(
            {
                if (hand.getParent() !== content) return@postDelayed
                hand
                    .animate()
                    .alpha(0f)
                    .setDuration(250)
                    .withEndAction({
                        content!!.removeView(hand)
                        nextBackdrop!!.setAlpha(0f)
                    })
            },
            5500,
        )
        return Runnable {
            motion!!.cancel()
            hand.animate().cancel()
            content!!.removeView(hand)
            backdrop!!.setTranslationX(0f)
            nextBackdrop!!.setTranslationX(0f)
            nextBackdrop!!.setAlpha(0f)
        }
    }

    private fun adjacentHomeCharacter(direction: Int): Int {
        for (i in HOME_CHARACTER_ORDER.indices) {
            if (HOME_CHARACTER_ORDER[i] != settings.character) continue
            val next = i + direction
            return if (next < 0 || next >= HOME_CHARACTER_ORDER.size) -1
            else HOME_CHARACTER_ORDER[next]
        }
        return -1
    }

    private fun swipeHomeCharacter(direction: Int) {
        val next = adjacentHomeCharacter(direction)
        if (next < 0) return
        settings.selectCharacter(next)
        settings.save(activity)
        showHome()
    }

}
