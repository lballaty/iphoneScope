// File: android/app/src/main/java/com/searchingfool/justscope/AdjustShader.kt
// Description: The live "Enhanced" view: the same picture adjustments as PictureAdjust.kt, as a GPU shader
//              (AGSL) applied to the camera view, so what you see while aiming matches the saved photo.
//              Needs Android 13 (API 33); on older phones the live view stays Original and photos are still
//              adjusted. Keep the maths here identical to PictureAdjust.tone / apply.
//              Also Bright view (iPhone BrightView.swift): +1..+4 stops in linear light on the live picture only.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.os.Build
import android.view.View

object AdjustShader {
    private const val SRC = """
        uniform shader image;
        uniform float hazeOffset;
        uniform float hazeSat;
        uniform float shadows;
        uniform float highlights;
        uniform float contrast;
        uniform float amount;
        uniform float threshold;
        uniform float2 texel;
        uniform float boost;

        half3 tone(half3 c) {
            float3 v = float3(c);
            if (hazeOffset > 0.0) {
                v = (v - hazeOffset) / (1.0 - hazeOffset);
                float l = dot(v, float3(0.299, 0.587, 0.114));
                v = l + (v - l) * hazeSat;
            }
            float l = clamp(dot(v, float3(0.299, 0.587, 0.114)), 0.0, 1.0);
            float d = 1.0 - l;
            float lifted = l + shadows * 1.6 * l * d * d * d - highlights * 1.6 * l * l * l * d;
            v *= (l > 0.0001) ? lifted / l : 1.0;
            v = 0.5 + (v - 0.5) * contrast;
            return half3(clamp(v, 0.0, 1.0));
        }

        half4 main(float2 p) {
            half4 c = image.eval(p);
            half3 v = tone(c.rgb);
            if (amount > 0.0) {
                half3 sum = half3(0.0);
                for (int dy = -1; dy <= 1; dy++) {
                    for (int dx = -1; dx <= 1; dx++) {
                        sum += tone(image.eval(p + float2(float(dx), float(dy)) * texel).rgb);
                    }
                }
                half3 d = v - sum / 9.0;
                half3 dd = sign(d) * max(abs(d) - half(threshold), half3(0.0));
                v = clamp(v + half(amount) * dd, 0.0, 1.0);
            }
            if (boost > 1.0) {
                // Bright view: more light in linear light (+1 stop doubles it), as the iPhone's exposure filter.
                float3 lin = pow(float3(v), float3(2.2));
                v = half3(clamp(pow(clamp(lin * boost, 0.0, 1.0), float3(1.0 / 2.2)), 0.0, 1.0));
            }
            return half4(v, c.a);
        }
    """

    val supported get() = Build.VERSION.SDK_INT >= 33

    /**
     * Applies (or with null, removes) the Enhanced view on [view]. [texel] is the size of one camera pixel in
     * view pixels, so Detail sharpens at the photo's scale. [brightStops]: Bright view, 0..4 stops more light on the
     * screen only (photos never pass through here).
     */
    fun apply(view: View, adjust: Adjustments?, darkLevel: Float, texel: Float, brightStops: Int = 0) {
        if (!supported) return
        val stops = brightStops.coerceIn(0, CameraSettings.BRIGHT_MAX)
        if ((adjust == null || adjust.isNeutral) && stops == 0) { view.setRenderEffect(null); return }
        val a = if (adjust == null || adjust.isNeutral) Adjustments() else adjust
        val s = RuntimeShader(SRC)
        s.setFloatUniform("boost", (1 shl stops).toFloat())
        s.setFloatUniform("hazeOffset", PictureAdjust.hazeOffset(a, darkLevel))
        s.setFloatUniform("hazeSat", 1f + 0.1f * a.haze)
        s.setFloatUniform("shadows", a.shadows / 10f)
        s.setFloatUniform("highlights", a.highlights / 10f)
        s.setFloatUniform("contrast", 1f + 0.08f * a.contrast)
        s.setFloatUniform("amount", PictureAdjust.detailAmount(a))
        s.setFloatUniform("threshold", PictureAdjust.detailThreshold(a))
        s.setFloatUniform("texel", texel, texel)
        view.setRenderEffect(RenderEffect.createRuntimeShaderEffect(s, "image"))
    }
}
