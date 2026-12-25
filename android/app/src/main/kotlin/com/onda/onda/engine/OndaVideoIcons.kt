package com.onda.onda.engine

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.drawable.Drawable

/**
 * Crisp custom Canvas/Vector Drawables for [OndaVideoActivity] so every control
 * looks like a modern YouTube / Material 3 Expressive player instead of raw Unicode glyphs.
 */
object OndaVideoIcons {

    private fun strokePaint(color: Int, strokeWidth: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = color
        style = Paint.Style.STROKE
        this.strokeWidth = strokeWidth
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }

    private fun fillPaint(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = color
        style = Paint.Style.FILL
    }

    private abstract class BaseVectorDrawable : Drawable() {
        override fun setAlpha(alpha: Int) {}
        override fun setColorFilter(colorFilter: ColorFilter?) {}
        @Deprecated("Deprecated in Java")
        override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
    }

    fun play(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val p = Path().apply {
                moveTo(w * 0.30f, h * 0.20f)
                lineTo(w * 0.80f, h * 0.50f)
                lineTo(w * 0.30f, h * 0.80f)
                close()
            }
            canvas.drawPath(p, fillPaint(color))
        }
    }

    fun pause(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val paint = fillPaint(color)
            val r = w * 0.06f
            canvas.drawRoundRect(RectF(w * 0.26f, h * 0.22f, w * 0.43f, h * 0.78f), r, r, paint)
            canvas.drawRoundRect(RectF(w * 0.57f, h * 0.22f, w * 0.74f, h * 0.78f), r, r, paint)
        }
    }

    fun replay(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val paint = strokePaint(color, w * 0.09f)
            val oval = RectF(w * 0.22f, h * 0.22f, w * 0.78f, h * 0.78f)
            canvas.drawArc(oval, -50f, 290f, false, paint)
            val arrow = Path().apply {
                moveTo(w * 0.50f, h * 0.12f)
                lineTo(w * 0.66f, h * 0.24f)
                lineTo(w * 0.49f, h * 0.34f)
            }
            canvas.drawPath(arrow, paint)
        }
    }

    fun seekSkip(forward: Boolean, color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val paint = strokePaint(color, w * 0.085f)
            val oval = RectF(w * 0.20f, h * 0.20f, w * 0.80f, h * 0.80f)
            if (forward) {
                canvas.drawArc(oval, -55f, 275f, false, paint)
                val arrow = Path().apply {
                    moveTo(w * 0.58f, h * 0.10f)
                    lineTo(w * 0.70f, h * 0.24f)
                    lineTo(w * 0.53f, h * 0.32f)
                }
                canvas.drawPath(arrow, paint)
            } else {
                canvas.drawArc(oval, -125f, -275f, false, paint)
                val arrow = Path().apply {
                    moveTo(w * 0.42f, h * 0.10f)
                    lineTo(w * 0.30f, h * 0.24f)
                    lineTo(w * 0.47f, h * 0.32f)
                }
                canvas.drawPath(arrow, paint)
            }
        }
    }

    fun chevronDown(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val p = Path().apply {
                moveTo(w * 0.24f, h * 0.38f)
                lineTo(w * 0.50f, h * 0.64f)
                lineTo(w * 0.76f, h * 0.38f)
            }
            canvas.drawPath(p, strokePaint(color, w * 0.09f))
        }
    }

    fun pip(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val s = strokePaint(color, w * 0.08f)
            canvas.drawRoundRect(RectF(w * 0.14f, h * 0.22f, w * 0.86f, h * 0.78f), w * 0.08f, w * 0.08f, s)
            canvas.drawRoundRect(RectF(w * 0.46f, h * 0.48f, w * 0.78f, h * 0.70f), w * 0.05f, w * 0.05f, fillPaint(color))
        }
    }

    fun settings(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val cx = w / 2f
            val cy = h / 2f
            val paint = strokePaint(color, w * 0.085f)
            canvas.drawCircle(cx, cy, w * 0.18f, paint)
            for (i in 0 until 6) {
                val angle = Math.toRadians(i * 60.0)
                val x1 = cx + (Math.cos(angle) * w * 0.27f).toFloat()
                val y1 = cy + (Math.sin(angle) * h * 0.27f).toFloat()
                val x2 = cx + (Math.cos(angle) * w * 0.38f).toFloat()
                val y2 = cy + (Math.sin(angle) * h * 0.38f).toFloat()
                canvas.drawLine(x1, y1, x2, y2, paint)
            }
        }
    }

    fun captions(active: Boolean, color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val paint = strokePaint(color, w * 0.075f)
            val rect = RectF(w * 0.14f, h * 0.24f, w * 0.86f, h * 0.76f)
            if (active) {
                canvas.drawRoundRect(rect, w * 0.1f, w * 0.1f, fillPaint(Color.argb(48, 255, 255, 255)))
            }
            canvas.drawRoundRect(rect, w * 0.1f, w * 0.1f, paint)
            canvas.drawLine(w * 0.28f, h * 0.45f, w * 0.56f, h * 0.45f, paint)
            canvas.drawLine(w * 0.28f, h * 0.60f, w * 0.72f, h * 0.60f, paint)
        }
    }

    fun rotate(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val paint = strokePaint(color, w * 0.08f)
            canvas.drawRoundRect(RectF(w * 0.20f, h * 0.36f, w * 0.80f, h * 0.74f), w * 0.08f, w * 0.08f, paint)
            val arc = RectF(w * 0.22f, h * 0.16f, w * 0.78f, h * 0.56f)
            canvas.drawArc(arc, -155f, 130f, false, paint)
            val tip = Path().apply {
                moveTo(w * 0.69f, h * 0.17f)
                lineTo(w * 0.78f, h * 0.27f)
                lineTo(w * 0.64f, h * 0.29f)
            }
            canvas.drawPath(tip, paint)
        }
    }

    fun sun(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val cx = w / 2f
            val cy = h / 2f
            canvas.drawCircle(cx, cy, w * 0.18f, fillPaint(color))
            val paint = strokePaint(color, w * 0.075f)
            for (i in 0 until 8) {
                val a = Math.toRadians(i * 45.0)
                canvas.drawLine(
                    cx + (Math.cos(a) * w * 0.27f).toFloat(),
                    cy + (Math.sin(a) * h * 0.27f).toFloat(),
                    cx + (Math.cos(a) * w * 0.39f).toFloat(),
                    cy + (Math.sin(a) * h * 0.39f).toFloat(),
                    paint,
                )
            }
        }
    }

    fun volume(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val cone = Path().apply {
                moveTo(w * 0.18f, h * 0.40f)
                lineTo(w * 0.34f, h * 0.40f)
                lineTo(w * 0.54f, h * 0.24f)
                lineTo(w * 0.54f, h * 0.76f)
                lineTo(w * 0.34f, h * 0.60f)
                lineTo(w * 0.18f, h * 0.60f)
                close()
            }
            canvas.drawPath(cone, fillPaint(color))
            val paint = strokePaint(color, w * 0.075f)
            canvas.drawArc(RectF(w * 0.46f, h * 0.34f, w * 0.72f, h * 0.66f), -50f, 100f, false, paint)
            canvas.drawArc(RectF(w * 0.44f, h * 0.22f, w * 0.86f, h * 0.78f), -50f, 100f, false, paint)
        }
    }

    fun headphones(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val paint = strokePaint(color, w * 0.09f)
            canvas.drawArc(RectF(w * 0.20f, h * 0.20f, w * 0.80f, h * 0.80f), 180f, 180f, false, paint)
            val fill = fillPaint(color)
            canvas.drawRoundRect(RectF(w * 0.16f, h * 0.48f, w * 0.32f, h * 0.78f), w * 0.06f, w * 0.06f, fill)
            canvas.drawRoundRect(RectF(w * 0.68f, h * 0.48f, w * 0.84f, h * 0.78f), w * 0.06f, w * 0.06f, fill)
        }
    }

    fun aspectFit(color: Int = Color.WHITE): Drawable = object : BaseVectorDrawable() {
        override fun draw(canvas: Canvas) {
            val w = bounds.width().toFloat()
            val h = bounds.height().toFloat()
            val paint = strokePaint(color, w * 0.08f)
            // Corner brackets
            val corners = listOf(
                Path().apply { moveTo(w * 0.18f, h * 0.38f); lineTo(w * 0.18f, h * 0.22f); lineTo(w * 0.34f, h * 0.22f) },
                Path().apply { moveTo(w * 0.66f, h * 0.22f); lineTo(w * 0.82f, h * 0.22f); lineTo(w * 0.82f, h * 0.38f) },
                Path().apply { moveTo(w * 0.18f, h * 0.62f); lineTo(w * 0.18f, h * 0.78f); lineTo(w * 0.34f, h * 0.78f) },
                Path().apply { moveTo(w * 0.66f, h * 0.78f); lineTo(w * 0.82f, h * 0.78f); lineTo(w * 0.82f, h * 0.62f) },
            )
            corners.forEach { canvas.drawPath(it, paint) }
        }
    }
}
