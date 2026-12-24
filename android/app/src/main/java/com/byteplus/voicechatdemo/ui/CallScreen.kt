package com.byteplus.voicechatdemo.ui

import android.app.Activity
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PathMeasure
import android.graphics.RenderEffect
import android.graphics.Shader
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.SystemClock
import android.renderscript.Allocation
import android.renderscript.Element
import android.renderscript.RenderScript
import android.renderscript.ScriptIntrinsicBlur
import android.view.Gravity
import android.view.MotionEvent
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import com.byteplus.voicechatdemo.Navigation
import com.byteplus.voicechatdemo.R
import com.byteplus.voicechatdemo.UiState
import com.byteplus.voicechatdemo.session.AgentController
import com.byteplus.voicechatdemo.config.AppSettings
import org.json.JSONObject

internal class CallScreen(
    activity: Activity,
    state: UiState,
    navigation: Navigation,
    private val controls: Controls,
) : ScreenUi(activity, state, navigation) {
    interface Controls {
        val calling: Boolean
        val muted: Boolean
        val cameraEnabled: Boolean
        val backCamera: Boolean
        val screenEnabled: Boolean
        val remoteVideoUser: String?
        val callSession: JSONObject?
        val agentStartConfirmed: Boolean
        val agentJoined: Boolean
        val agentStage: Int
        fun toggleMicrophone()
        fun toggleCamera()
        fun toggleScreen()
        fun endCall()
        fun switchCamera(): Boolean
        fun clearRemoteVideo()
        fun isAgentUser(userId: String?): Boolean
    }

    private var videoContainer: FrameLayout? = null
    private var localPreview: FrameLayout? = null
    private var digitalHumanLoading: View? = null
    private var callBackground: ImageView? = null
    private var callHeaderAvatar: ImageView? = null
    private var callLargeAvatar: ImageView? = null
    private var speakingRipple: View? = null
    private var speakingRippleStartedAt: Long = 0
    private var callName: TextView? = null
    private var callStatusRow: LinearLayout? = null
    private var callSpinner: ProgressBar? = null
    private var callStatus: TextView? = null
    private var agentStateView: TextView? = null
    private var trialCountdown: TextView? = null
    private var subtitleScroll: ScrollView? = null
    private var subtitleSwipeArea: View? = null
    private var subtitleDismissed: Boolean = false
    private var subtitleHistory: LinearLayout? = null
    private var lastSubtitleText: TextView? = null
    private var lastSubtitleUser: String? = null
    private var lastSubtitleRound: String? = null
    private var lastSubtitleComplete: Boolean = false
    private var completedSubtitleText: String = ""
    private var micControl: View? = null
    private var cameraControl: View? = null
    private var screenControl: View? = null

    val hasVideoContainer get() = videoContainer != null
    val hasSubtitleHistory get() = subtitleHistory != null
    val hasLocalPreview get() = localPreview != null

    fun invalidateMediaControls() {
        micControl?.invalidate()
        cameraControl?.invalidate()
        screenControl?.invalidate()
    }

    fun setTrialCountdown(value: String) { trialCountdown?.text = value }

    fun prepareRelease() {
        speakingRipple?.visibility = View.GONE
        digitalHumanLoading?.visibility = View.GONE
    }

    fun showRemoteVideo(): TextureView {
        if (speakingRipple != null)
            speakingRipple!!.setVisibility(View.GONE)
        val surface = TextureView(activity)
        videoContainer!!.setBackgroundColor(Color.BLACK)
        videoContainer!!.setForeground(null)
        videoContainer!!.setClipToOutline(false)
        videoContainer!!.setLayoutParams(FrameLayout.LayoutParams(-1, -1))
        videoContainer!!.removeAllViews()
        videoContainer!!.addView(surface, FrameLayout.LayoutParams(-1, -1))
        return surface
    }

    fun showVoiceCall() {
        val container = videoContainer ?: return
        val avatar = callLargeAvatar ?: return
        val avatarSize =
            Math.min(
                (activity.getResources().getDisplayMetrics().widthPixels * .66f).toInt(),
                Math.min(
                    dp(260f),
                    (activity.getResources().getDisplayMetrics().heightPixels * .34f).toInt(),
                ),
            )
        val avatarRadius =
            Math.round(avatarSize / activity.getResources().getDisplayMetrics().density)
        container.setBackground(shape(-0xe5e6d8, avatarRadius))
        val ring = shape(Color.TRANSPARENT, avatarRadius)
        ring!!.setStroke(dp(4f), WHITE)
        container.setForeground(ring)
        container.setClipToOutline(true)
        val centerParams = FrameLayout.LayoutParams(avatarSize, avatarSize, Gravity.CENTER)
        centerParams.bottomMargin = dp(95f)
        container.setLayoutParams(centerParams)
        (avatar.parent as? ViewGroup)?.removeView(avatar)
        container.removeAllViews()
        val avatarParams = FrameLayout.LayoutParams(-1, -1)
        avatarParams.setMargins(dp(5f), dp(5f), dp(5f), dp(5f))
        container.addView(avatar, avatarParams)
        container.setVisibility(View.VISIBLE)
        digitalHumanLoading?.setVisibility(View.GONE)
        callHeaderAvatar?.setVisibility(View.VISIBLE)
        callStatusRow?.setVisibility(
            if (controls.agentStartConfirmed && controls.agentJoined) View.GONE else View.VISIBLE
        )
        if (controls.agentStartConfirmed && controls.agentJoined) {
            setAgentState(controls.agentStage)
        }
    }

    fun updateSubtitleVisibility() {
        val enabled = settings.subtitle
        subtitleScroll!!.setAlpha(1f)
        subtitleScroll!!.setTranslationX(0f)
        subtitleScroll!!.setVisibility(
            if (enabled && !subtitleDismissed) View.VISIBLE else View.GONE
        )
        subtitleSwipeArea!!.setVisibility(
            if (enabled && subtitleDismissed) View.VISIBLE else View.GONE
        )
    }

    fun clearSubtitles() {
        subtitleHistory?.removeAllViews()
        subtitleScroll?.scrollTo(0, 0)
        lastSubtitleText = null
        lastSubtitleUser = null
        lastSubtitleRound = null
        lastSubtitleComplete = false
        completedSubtitleText = ""
    }

    fun addSubtitle(item: JSONObject?) {
        val text = item!!.optString("text")
        val user = item!!.optString("userId")
        if (text!!.isEmpty() || controls.callSession == null) return
        val fromBot = controls.isAgentUser(user)
        val botUsesDeltas = fromBot && AgentController.subtitleMode(settings) == 1
        if (!fromBot && user != controls.callSession!!.optString("userId")) return
        val followLatest =
            (subtitleScroll != null &&
                ((subtitleHistory!!.getHeight() -
                    subtitleScroll!!.getScrollY() -
                    subtitleScroll!!.getHeight()) <= dp(30f)))
        val round = item!!.optString("roundId")
        val mergeSeedOneRound =
            fromBot && !botUsesDeltas && round.isNotEmpty()
        val sameMessage =
            (lastSubtitleText != null &&
                user == lastSubtitleUser &&
                round == lastSubtitleRound &&
                (!lastSubtitleComplete || mergeSeedOneRound))
        val displayedText =
            if (mergeSeedOneRound)
                (if (sameMessage) completedSubtitleText else "") + text
            else text
        if (sameMessage) {
            lastSubtitleText!!.setText(
                if (botUsesDeltas) lastSubtitleText!!.getText().toString() + text!!
                else displayedText
            )
        } else {
            val row = LinearLayout(activity)
            row.setGravity(if (fromBot) Gravity.TOP else Gravity.RIGHT)
            if (!fromBot) row.setOrientation(LinearLayout.VERTICAL)
            val rowParams = LinearLayout.LayoutParams(-1, -2)
            rowParams.bottomMargin = dp(14f)
            subtitleHistory!!.addView(row, rowParams)
            if (fromBot) {
                val icon =
                    avatar(
                        if (settings.realtime) R.drawable.end_to_end_agent_one
                        else AVATARS[settings.character],
                        30,
                        false,
                    )
                val iconParams = LinearLayout.LayoutParams(dp(30f), dp(30f))
                iconParams.rightMargin = dp(10f)
                row.addView(icon, iconParams)
            } else {
                val sender = LinearLayout(activity)
                sender.setGravity(Gravity.CENTER_VERTICAL or Gravity.RIGHT)
                val senderParams = LinearLayout.LayoutParams(-1, -2)
                senderParams.bottomMargin = dp(6f)
                row.addView(sender, senderParams)
                val icon =
                    object : View(activity) {
                        private val paint: Paint = Paint(Paint.ANTI_ALIAS_FLAG)

                        protected override fun onDraw(canvas: Canvas) {
                            val width = getWidth().toFloat()
                            val height = getHeight().toFloat()
                            paint.setColor(-0x768c08)
                            canvas!!.drawCircle(width / 2, height / 2, width / 2, paint)
                            canvas!!.save()
                            val mask = Path()
                            mask.addCircle(width / 2, height / 2, width / 2, Path.Direction.CW)
                            canvas!!.clipPath(mask)
                            paint.setColor(WHITE)
                            canvas!!.drawCircle(width / 2, height * .4f, width * .18f, paint)
                            canvas!!.drawOval(
                                width * .17f,
                                height * .63f,
                                width * .83f,
                                height * 1.25f,
                                paint,
                            )
                            canvas!!.restore()
                        }
                    }
                sender.addView(icon, LinearLayout.LayoutParams(dp(30f), dp(30f)))
                val name = text("ME", 14, WHITE, false)
                name!!.setPadding(dp(7f), 0, 0, 0)
                sender.addView(name)
            }
            lastSubtitleText = text(text, 17, WHITE, false)
            lastSubtitleText!!.setPadding(dp(12f), dp(9f), dp(12f), dp(9f))
            lastSubtitleText!!.setBackground(shape(if (fromBot) -0x66e1e7d3 else -0x33eaede1, 17))
            val bubbleParams = LinearLayout.LayoutParams(-2, -2)
            if (!fromBot) bubbleParams.gravity = Gravity.RIGHT
            row.addView(lastSubtitleText, bubbleParams)
            lastSubtitleText!!.setText(displayedText)
        }
        lastSubtitleUser = user
        lastSubtitleRound = round
        lastSubtitleComplete =
            if (fromBot && !botUsesDeltas) item!!.optBoolean("definite")
            else item!!.optBoolean("paragraph")
        completedSubtitleText =
            if (mergeSeedOneRound && lastSubtitleComplete)
                lastSubtitleText!!.getText().toString()
            else if (mergeSeedOneRound && sameMessage) completedSubtitleText
            else ""
        if (followLatest && subtitleScroll!!.getVisibility() == View.VISIBLE)
            subtitleScroll!!.post({
                if (subtitleScroll != null) subtitleScroll!!.fullScroll(View.FOCUS_DOWN)
            })
    }

    fun setAgentState(stage: Int) {
        if (agentStateView == null) return
        if (speakingRipple != null) {
            val speaking =
                (stage == 3 &&
                    controls.remoteVideoUser == null &&
                    (digitalHumanLoading == null ||
                        digitalHumanLoading!!.getVisibility() != View.VISIBLE))
            if (speaking && speakingRipple!!.getVisibility() != View.VISIBLE) {
                speakingRippleStartedAt = SystemClock.uptimeMillis()
                speakingRipple!!.setVisibility(View.VISIBLE)
            } else if (!speaking) {
                speakingRipple!!.setVisibility(View.GONE)
            }
        }
        val label: String?
        when (stage) {
            1 -> label = "Listening..."
            2 -> label = "Thinking..."
            3 -> label = "Answering..."
            4 -> label = "Interrupted"
            else -> label = null
        }
        agentStateView!!.setVisibility(if (label == null) View.GONE else View.VISIBLE)
        if (label != null) agentStateView!!.setText(label)
        if (digitalHumanLoading != null && digitalHumanLoading!!.getVisibility() == View.VISIBLE) {
            agentStateView!!.setVisibility(View.GONE)
        }
    }

    fun showCall(status: String?) {
        base("call")
        val portrait =
            if (settings.realtime) R.drawable.end_to_end_agent_one else AVATARS[settings.character]
        callBackground = ImageView(activity)
        setCallBackground(portrait)
        callBackground!!.setScaleType(ImageView.ScaleType.CENTER_CROP)
        root!!.addView(callBackground, FrameLayout.LayoutParams(-1, -1))
        val shade = View(activity)
        shade.setBackground(
            GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(-0x4bede6cd, -0x57dbe6c8, -0x16eff1e6, -0xf4f4eb),
            )
        )
        root!!.addView(shade, FrameLayout.LayoutParams(-1, -1))
        val avatarSize =
            Math.min(
                (activity.getResources().getDisplayMetrics().widthPixels * .66f).toInt(),
                Math.min(dp(260f), (activity.getResources().getDisplayMetrics().heightPixels * .34f).toInt()),
            )
        val rippleSize = (avatarSize * 1.6f).toInt()
        speakingRipple =
            object : View(activity) {
                private val paint: Paint = Paint(Paint.ANTI_ALIAS_FLAG)

                protected override fun onDraw(canvas: Canvas) {
                    super.onDraw(canvas)
                    val elapsed = SystemClock.uptimeMillis() - speakingRippleStartedAt
                    paint.setColor(WHITE)
                    paint.setStyle(Paint.Style.STROKE)
                    paint.setStrokeWidth(dp(2f).toFloat())
                    for (index in 0..2) {
                        val progress = ((elapsed + index * 600) % 1800) / 1800f
                        val fade = if (progress < .12f) progress / .12f else (1f - progress) / .88f
                        paint.setAlpha((184 * fade).toInt())
                        val scale = .96f + .52f * (1f - (1f - progress) * (1f - progress))
                        canvas!!.drawCircle(
                            getWidth() / 2f,
                            getHeight() / 2f,
                            avatarSize / 2f * scale,
                            paint,
                        )
                    }
                    postInvalidateOnAnimation()
                }
            }
        speakingRipple!!.setVisibility(View.GONE)
        val rippleParams = FrameLayout.LayoutParams(rippleSize, rippleSize, Gravity.CENTER)
        rippleParams.bottomMargin = dp(95f)
        root!!.addView(speakingRipple, rippleParams)
        videoContainer = FrameLayout(activity)
        val avatarRadius = Math.round(avatarSize / activity.getResources().getDisplayMetrics().density)
        videoContainer!!.setBackground(shape(-0xe5e6d8, avatarRadius))
        val ring = shape(Color.TRANSPARENT, avatarRadius)
        ring!!.setStroke(dp(4f), WHITE)
        videoContainer!!.setForeground(ring)
        videoContainer!!.setClipToOutline(true)
        val centerParams = FrameLayout.LayoutParams(avatarSize, avatarSize, Gravity.CENTER)
        centerParams.bottomMargin = dp(95f)
        root!!.addView(videoContainer, centerParams)
        callLargeAvatar = ImageView(activity)
        callLargeAvatar!!.setImageResource(portrait)
        callLargeAvatar!!.setScaleType(ImageView.ScaleType.CENTER_CROP)
        val avatarParams = FrameLayout.LayoutParams(-1, -1)
        avatarParams.setMargins(dp(5f), dp(5f), dp(5f), dp(5f))
        videoContainer!!.addView(callLargeAvatar, avatarParams)

        subtitleScroll = ScrollView(activity)
        subtitleScroll!!.setFillViewport(false)
        subtitleScroll!!.setVerticalScrollBarEnabled(false)
        val transcriptParams = FrameLayout.LayoutParams(-1, -1)
        transcriptParams.topMargin = dp(108f)
        transcriptParams.bottomMargin = dp(215f)
        root!!.addView(subtitleScroll, transcriptParams)
        subtitleSwipeArea = View(activity)
        root!!.addView(subtitleSwipeArea, FrameLayout.LayoutParams(transcriptParams))
        val transcript = subtitleScroll
        val subtitleGesture =
            object : View.OnTouchListener {
                private var startX: Float = 0.toFloat()
                private var startY: Float = 0.toFloat()

                public override fun onTouch(view: View?, event: MotionEvent?): Boolean {
                    val travel = Math.max(dp(160f).toFloat(), root!!.getWidth() * .65f)
                    if (event!!.getActionMasked() == MotionEvent.ACTION_DOWN) {
                        startX = event!!.getRawX()
                        startY = event!!.getRawY()
                        transcript!!.animate().cancel()
                        if (subtitleDismissed) {
                            transcript!!.setVisibility(View.VISIBLE)
                            transcript!!.setAlpha(0f)
                            transcript!!.setTranslationX(travel)
                        }
                    } else if (event!!.getActionMasked() == MotionEvent.ACTION_MOVE) {
                        val dx = event!!.getRawX() - startX
                        val dy = event!!.getRawY() - startY
                        if (Math.abs(dx) > dp(12f) && Math.abs(dx) > Math.abs(dy) * 1.2f) {
                            val progress =
                                Math.min(
                                    1f,
                                    Math.max(0f, (if (subtitleDismissed) -dx else dx) / travel),
                                )
                            transcript!!.setAlpha(
                                if (subtitleDismissed) progress else 1f - progress
                            )
                            transcript!!.setTranslationX(
                                if (subtitleDismissed) travel * (1f - progress)
                                else travel * progress
                            )
                        }
                    } else if (
                        (event!!.getActionMasked() == MotionEvent.ACTION_UP ||
                            event!!.getActionMasked() == MotionEvent.ACTION_CANCEL)
                    ) {
                        val dx = event!!.getRawX() - startX
                        val dy = event!!.getRawY() - startY
                        val finish =
                            (event!!.getActionMasked() == MotionEvent.ACTION_UP &&
                                Math.abs(dx) > dp(64f) &&
                                Math.abs(dx) > Math.abs(dy) * 1.5f &&
                                (if (subtitleDismissed) dx < 0 else dx > 0))
                        val hide = if (finish) !subtitleDismissed else subtitleDismissed
                        subtitleDismissed = hide
                        transcript!!
                            .animate()
                            .alpha(if (hide) 0f else 1f)
                            .translationX(if (hide) travel else 0f)
                            .setDuration(200)
                            .withEndAction({
                                if (subtitleScroll !== transcript) return@withEndAction
                                updateSubtitleVisibility()
                                if (finish && !hide)
                                    transcript!!.post({
                                        if (subtitleScroll === transcript)
                                            transcript!!.fullScroll(View.FOCUS_DOWN)
                                    })
                            })
                            .start()
                    }
                    return view === subtitleSwipeArea
                }
            }
        subtitleScroll!!.setOnTouchListener(subtitleGesture)
        subtitleSwipeArea!!.setOnTouchListener(subtitleGesture)
        subtitleHistory = column()
        subtitleHistory!!.setPadding(dp(15f), 0, dp(15f), dp(8f))
        subtitleScroll!!.addView(subtitleHistory)
        subtitleDismissed = false
        updateSubtitleVisibility()
        lastSubtitleText = null
        lastSubtitleUser = null
        lastSubtitleRound = null
        lastSubtitleComplete = false

        val header = LinearLayout(activity)
        header.setGravity(Gravity.CENTER_VERTICAL)
        header.setPadding(dp(18f), dp(18f), dp(18f), 0)
        root!!.addView(header, FrameLayout.LayoutParams(-1, dp(78f), Gravity.TOP))
        callHeaderAvatar = avatar(portrait, 42, false)
        header.addView(callHeaderAvatar, LinearLayout.LayoutParams(dp(42f), dp(42f)))
        callName =
            text(
                if (settings.realtime) END_TO_END_NAME else NAMES[settings.character],
                18,
                WHITE,
                false,
            )
        callName!!.setPadding(dp(12f), 0, 0, 0)
        header.addView(callName, LinearLayout.LayoutParams(0, -2, 1f))
        val gear = text("⚙", 25, WHITE, false)
        gear!!.setGravity(Gravity.CENTER)
        gear!!.setBackground(shape(0x660F1018, 30))
        header.addView(gear, LinearLayout.LayoutParams(dp(44f), dp(44f)))
        gear!!.setOnClickListener({ v -> navigation.showCallSettings() })

        val controlPanel = column()
        controlPanel!!.setGravity(Gravity.CENTER_HORIZONTAL)
        controlPanel!!.setPadding(dp(15f), 0, dp(15f), dp(22f))
        root!!.addView(controlPanel, FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM))
        callStatusRow = LinearLayout(activity)
        callStatusRow!!.setGravity(Gravity.CENTER)
        controlPanel!!.addView(callStatusRow)
        callSpinner = ProgressBar(activity, null, android.R.attr.progressBarStyleSmall)
        callSpinner!!.setIndeterminateTintList(ColorStateList.valueOf(-0xc68401))
        callStatusRow!!.addView(callSpinner, LinearLayout.LayoutParams(dp(20f), dp(20f)))
        callStatus = text(status, 17, -0x3a362b, false)
        callStatus!!.setPadding(dp(12f), 0, 0, 0)
        callStatusRow!!.addView(callStatus)
        agentStateView = text("", 17, WHITE, false)
        agentStateView!!.setGravity(Gravity.CENTER)
        agentStateView!!.setVisibility(View.GONE)
        controlPanel!!.addView(agentStateView, LinearLayout.LayoutParams(-1, dp(20f)))
        gap(controlPanel, 32)
        val buttons = LinearLayout(activity)
        buttons.setGravity(Gravity.CENTER)
        controlPanel!!.addView(buttons)
        micControl = control(buttons, 0, { !controls.muted })
        micControl!!.setOnClickListener({ v -> controls.toggleMicrophone() })
        screenControl = control(buttons, 1, { controls.screenEnabled })
        screenControl!!.setOnClickListener({ v -> controls.toggleScreen() })
        cameraControl = control(buttons, 2, { controls.cameraEnabled })
        cameraControl!!.setOnClickListener({ v -> controls.toggleCamera() })
        updateVisionControls()
        val end = control(buttons, 3, { true })
        end!!.setOnClickListener({ v -> controls.endCall() })
        gap(controlPanel, 12)
        trialCountdown = text("Free trial duration: 30:00", 13, -0x3a362b, false)
        trialCountdown!!.setGravity(Gravity.CENTER)
        controlPanel!!.addView(trialCountdown)
        if (AgentController.selectedAvatar(settings)) showDigitalHumanLoading()
    }

    fun showDigitalHumanLoading() {
        if (videoContainer == null || root == null) return
        if (digitalHumanLoading == null) {
            val loading = FrameLayout(activity)
            loading.setBackground(
                GradientDrawable(
                    GradientDrawable.Orientation.TOP_BOTTOM,
                    intArrayOf(-0xdbdec8, -0x182637, -0x30a, -0x121c2e, -0xdbdec8),
                )
            )
            val content = column()
            content!!.setGravity(Gravity.CENTER_HORIZONTAL)
            loading.addView(content, FrameLayout.LayoutParams(-1, -2, Gravity.CENTER))

            val outline = Path()
            outline.moveTo(175f, 245f)
            outline.cubicTo(175f, 216f, 150f, 208f, 145f, 173f)
            outline.cubicTo(126f, 170f, 118f, 138f, 133f, 122f)
            outline.cubicTo(127f, 49f, 158f, 2f, 225f, 2f)
            outline.cubicTo(293f, 2f, 324f, 48f, 320f, 123f)
            outline.cubicTo(341f, 138f, 327f, 169f, 310f, 173f)
            outline.cubicTo(301f, 207f, 276f, 215f, 276f, 244f)
            outline.cubicTo(276f, 271f, 302f, 280f, 338f, 290f)
            outline.cubicTo(380f, 299f, 421f, 298f, 431f, 322f)
            outline.cubicTo(454f, 401f, 468f, 505f, 440f, 545f)
            outline.cubicTo(350f, 531f, 105f, 526f, 25f, 512f)
            outline.cubicTo(-5f, 478f, 6f, 381f, 31f, 307f)
            outline.cubicTo(64f, 290f, 131f, 286f, 154f, 276f)
            outline.cubicTo(171f, 265f, 175f, 254f, 175f, 245f)
            val measure = PathMeasure(outline, false)
            val startedAt = SystemClock.uptimeMillis()
            val drawing =
                object : View(activity) {
                    private val paint: Paint = Paint(Paint.ANTI_ALIAS_FLAG)
                    private val traced: Path = Path()
                    private val gradient: LinearGradient =
                        LinearGradient(
                            0f,
                            0f,
                            457f,
                            549f,
                            intArrayOf(-0x986d01, -0x2f6c01, -0x62001d),
                            null,
                            Shader.TileMode.CLAMP,
                        )

                    protected override fun onDraw(canvas: Canvas) {
                        super.onDraw(canvas)
                        canvas!!.save()
                        val scale = Math.min(getWidth() / 457f, getHeight() / 549f)
                        canvas!!.translate(
                            (getWidth() - 457 * scale) / 2,
                            (getHeight() - 549 * scale) / 2,
                        )
                        canvas!!.scale(scale, scale)
                        paint.setStyle(Paint.Style.STROKE)
                        paint.setStrokeWidth(4f)
                        paint.setStrokeCap(Paint.Cap.ROUND)
                        paint.setColor(0x284A78E9)
                        paint.setShader(null)
                        canvas!!.drawPath(outline, paint)
                        traced.rewind()
                        val progress = ((SystemClock.uptimeMillis() - startedAt) % 3200) / 3200f
                        measure.getSegment(0f, measure.getLength() * progress, traced, true)
                        paint.setShader(gradient)
                        paint.setAlpha(255)
                        canvas!!.drawPath(traced, paint)
                        canvas!!.restore()
                        postInvalidateOnAnimation()
                    }
                }
            val width =
                Math.min(dp(280f), (activity.getResources().getDisplayMetrics().widthPixels * .66f).toInt())
            content!!.addView(drawing, LinearLayout.LayoutParams(width, width * 549 / 457))
            val caption = text("Digital Human is loading...", 18, -0x989485, true)
            caption!!.setGravity(Gravity.CENTER)
            val captionParams = LinearLayout.LayoutParams(-1, dp(32f))
            captionParams.topMargin = dp(24f)
            content!!.addView(caption, captionParams)
            digitalHumanLoading = loading
            root!!.addView(
                loading,
                root!!.indexOfChild(videoContainer),
                FrameLayout.LayoutParams(-1, -1),
            )
        }
        digitalHumanLoading!!.setVisibility(View.VISIBLE)
        videoContainer!!.setVisibility(View.INVISIBLE)
        if (callHeaderAvatar != null) callHeaderAvatar!!.setVisibility(View.INVISIBLE)
        if (callStatusRow != null) callStatusRow!!.setVisibility(View.GONE)
        if (agentStateView != null) agentStateView!!.setVisibility(View.GONE)
        if (speakingRipple != null) speakingRipple!!.setVisibility(View.GONE)
    }

    fun hideDigitalHumanLoading() {
        if (digitalHumanLoading == null || digitalHumanLoading!!.getVisibility() != View.VISIBLE)
            return
        digitalHumanLoading!!.setVisibility(View.GONE)
        if (videoContainer != null) videoContainer!!.setVisibility(View.VISIBLE)
        if (callHeaderAvatar != null) callHeaderAvatar!!.setVisibility(View.VISIBLE)
        if (callStatusRow != null) {
            callStatusRow!!.setVisibility(
                if (controls.agentStartConfirmed && controls.agentJoined) View.GONE else View.VISIBLE
            )
        }
        if (controls.agentStartConfirmed && controls.agentJoined) setAgentState(controls.agentStage)
    }

    fun setCallBackground(portrait: Int) {
        if (Build.VERSION.SDK_INT >= 31) {
            callBackground!!.setImageResource(portrait)
            callBackground!!.setRenderEffect(
                RenderEffect.createBlurEffect(
                    dp(35f).toFloat(),
                    dp(35f).toFloat(),
                    Shader.TileMode.CLAMP,
                )
            )
        } else {
            val options = BitmapFactory.Options()
            options.inSampleSize = 8
            val source = BitmapFactory.decodeResource(activity.getResources(), portrait, options)
            if (source != null) {
                val blurred = source!!.copy(Bitmap.Config.ARGB_8888, true)
                source!!.recycle()
                val script = RenderScript.create(activity)
                val input = Allocation.createFromBitmap(script, blurred)
                val output = Allocation.createTyped(script, input!!.getType())
                val blur = ScriptIntrinsicBlur.create(script, Element.U8_4(script))
                blur!!.setRadius(25f)
                blur!!.setInput(input)
                blur!!.forEach(output)
                output!!.copyTo(blurred)
                blur!!.destroy()
                input!!.destroy()
                output!!.destroy()
                script!!.destroy()
                callBackground!!.setImageBitmap(blurred)
            }
        }
    }

    fun updateVisionControls() {
        if (screenControl != null)
            screenControl!!.setVisibility(
                if (AgentController.visionEnabled(settings)) View.VISIBLE else View.GONE
            )
        if (cameraControl != null)
            cameraControl!!.setVisibility(
                if (!settings.realtime && settings.character == 2) View.GONE else View.VISIBLE
            )
        if (cameraControl != null)
            cameraControl!!.setEnabled(
                !settings.webSearch
            )
        if (cameraControl != null)
            cameraControl!!.setAlpha(if (cameraControl!!.isEnabled()) 1f else .45f)
    }

    fun showLocalPreview(): TextureView {
        localPreview = FrameLayout(activity)
        val background = shape(-0xefe4d7, 18)
        background!!.setStroke(dp(1f), -0xafac9e)
        localPreview!!.setBackground(background)
        localPreview!!.setClipToOutline(true)
        localPreview!!.setElevation(dp(10f).toFloat())
        val surface = TextureView(activity)
        localPreview!!.addView(surface, FrameLayout.LayoutParams(-1, -1))
        val flip =
            object : View(activity) {
                private val paint: Paint = Paint(Paint.ANTI_ALIAS_FLAG)
                private val arrow: Path = Path()

                protected override fun onDraw(canvas: Canvas) {
                    val cx = getWidth() / 2f
                    val cy = getHeight() / 2f
                    val radius = dp(8f).toFloat()
                    paint.setStyle(Paint.Style.FILL)
                    paint.setColor(-0x339b9b95)
                    canvas!!.drawCircle(cx, cy, dp(15f).toFloat(), paint)
                    paint.setColor(WHITE)
                    paint.setStyle(Paint.Style.STROKE)
                    paint.setStrokeWidth(dp(2f).toFloat())
                    canvas!!.drawArc(
                        cx - radius,
                        cy - radius,
                        cx + radius,
                        cy + radius,
                        200f,
                        130f,
                        false,
                        paint,
                    )
                    canvas!!.drawArc(
                        cx - radius,
                        cy - radius,
                        cx + radius,
                        cy + radius,
                        20f,
                        130f,
                        false,
                        paint,
                    )
                    paint.setStyle(Paint.Style.FILL)
                    arrow.rewind()
                    arrow.moveTo(cx + dp(11f), cy - dp(5f))
                    arrow.lineTo(cx + dp(5f), cy - dp(8f))
                    arrow.lineTo(cx + dp(5f), cy - dp(2f))
                    arrow.close()
                    canvas!!.drawPath(arrow, paint)
                    arrow.rewind()
                    arrow.moveTo(cx - dp(11f), cy + dp(5f))
                    arrow.lineTo(cx - dp(5f), cy + dp(8f))
                    arrow.lineTo(cx - dp(5f), cy + dp(2f))
                    arrow.close()
                    canvas!!.drawPath(arrow, paint)
                }
            }
        flip.setContentDescription(
            if (controls.backCamera) "Switch to front camera" else "Switch to rear camera"
        )
        val flipParams = FrameLayout.LayoutParams(dp(40f), dp(40f), Gravity.TOP or Gravity.RIGHT)
        flipParams.setMargins(0, dp(4f), dp(4f), 0)
        localPreview!!.addView(flip, flipParams)
        flip.setOnClickListener({ v ->
            if (!controls.switchCamera()) return@setOnClickListener
            flip.setContentDescription(
                if (controls.backCamera) "Switch to front camera" else "Switch to rear camera"
            )
        })
        val params = FrameLayout.LayoutParams(dp(128f), dp(216f), Gravity.TOP or Gravity.RIGHT)
        params.setMargins(0, dp(80f), dp(16f), 0)
        root!!.addView(localPreview, params)

        return surface
    }

    fun hideLocalPreview() {
        if (localPreview != null) {
            root!!.removeView(localPreview)
            localPreview = null
        }
    }

    fun setCallStatus(value: String?) {
        if (callStatusRow == null) return
        callStatusRow!!.setVisibility(
            if (
                (value == null ||
                    (digitalHumanLoading != null &&
                        digitalHumanLoading!!.getVisibility() == View.VISIBLE))
            )
                View.GONE
            else View.VISIBLE
        )
        if (value != null) callStatus!!.setText(value)
        callSpinner!!.setVisibility(if ("AI preparing..." == value) View.VISIBLE else View.GONE)
    }

    fun refreshCallSettings(previous: AppSettings?) {
        if (subtitleScroll != null) {
            if (settings.subtitle && !previous!!.subtitle) subtitleDismissed = false
            subtitleScroll!!.animate().cancel()
            updateSubtitleVisibility()
            if (settings.subtitle && !previous!!.subtitle)
                subtitleScroll!!.post({
                    if (subtitleScroll != null) subtitleScroll!!.fullScroll(View.FOCUS_DOWN)
                })
        }
        if (
            previous!!.character != settings.character || previous!!.realtime != settings.realtime
        ) {
            val portrait =
                if (settings.realtime) R.drawable.end_to_end_agent_one
                else AVATARS[settings.character]
            callName!!.setText(
                if (settings.realtime) END_TO_END_NAME else NAMES[settings.character]
            )
            callHeaderAvatar!!.setImageResource(portrait)
            callLargeAvatar!!.setImageResource(portrait)
            setCallBackground(portrait)
        }
        val avatarChanged =
            AgentController.selectedAvatar(previous) != AgentController.selectedAvatar(settings)
        if (avatarChanged) {
            if (AgentController.selectedAvatar(settings)) {
                if (controls.remoteVideoUser == null) showDigitalHumanLoading()
            } else {
                controls.clearRemoteVideo()
                showVoiceCall()
            }
        }
    }

    fun clearCallViews() {
        videoContainer = null
        digitalHumanLoading = null
        callBackground = null
        callHeaderAvatar = null
        callLargeAvatar = null
        speakingRipple = null
        callName = null
        callStatusRow = null
        callSpinner = null
        callStatus = null
        agentStateView = null
        trialCountdown = null
        subtitleScroll = null
        subtitleSwipeArea = null
        subtitleDismissed = false
        subtitleHistory = null
        lastSubtitleText = null
        lastSubtitleUser = null
        lastSubtitleRound = null
        micControl = null
        screenControl = null
        cameraControl = null
    }
}
