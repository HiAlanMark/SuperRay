import Metal
import MetalKit
import SwiftUI

// MARK: - Hardware-Accelerated Dynamic Ambient Light Renderer
// True optical light physics: 75%+ clean unlit negative space (deep obsidian in Dark Mode, crisp porcelain in Light Mode)
// with 4 spatially separated, independently gliding translucent beams of light (bright optical core + soft frosted falloff)
// that NEVER melt together into muddy paint!

struct GeminiMetalFluidView: View {
    let status: SuperRayConnectionStatus
    let isSynthesizing: Bool
    let isDark: Bool
    let reduceMotion: Bool

    var body: some View {
        if GeminiMetalPipeline.shared != nil {
            GeminiPlatformMTKRepresentable(
                status: status,
                isSynthesizing: isSynthesizing,
                isDark: isDark,
                reduceMotion: reduceMotion
            )
        } else {
            (isDark ? Color(red: 0.020, green: 0.022, blue: 0.035) : Color(red: 0.973, green: 0.976, blue: 0.988))
        }
    }
}

// MARK: - Singleton Compiled Metal Pipeline Cache

private final class GeminiMetalPipeline: @unchecked Sendable {
    static let shared: GeminiMetalPipeline? = GeminiMetalPipeline()

    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let pipelineState: MTLRenderPipelineState

    private init?() {
        guard let dev = MTLCreateSystemDefaultDevice(),
              let queue = dev.makeCommandQueue() else {
            return nil
        }

        let options = MTLCompileOptions()
        options.mathMode = .fast

        guard let library = try? dev.makeLibrary(source: Self.mslShaderSource, options: options),
              let vertexFn = library.makeFunction(name: "geminiFullscreenVertex"),
              let fragmentFn = library.makeFunction(name: "geminiDynamicLightFragment") else {
            return nil
        }

        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vertexFn
        desc.fragmentFunction = fragmentFn
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm

        guard let pso = try? dev.makeRenderPipelineState(descriptor: desc) else {
            return nil
        }

        self.device = dev
        self.commandQueue = queue
        self.pipelineState = pso
    }

    // Pure Dynamic Optical Light Shader:
    // Distinct, localized moving light sources with luminous cores & frosted falloff over clean dark/light glass.
    private static let mslShaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct VertexOut {
        float4 position [[position]];
    };

    vertex VertexOut geminiFullscreenVertex(uint vid [[vertex_id]]) {
        VertexOut out;
        float2 pos = float2((vid << 1) & 2, vid & 2);
        out.position = float4(pos * 2.0 - 1.0, 0.0, 1.0);
        return out;
    }

    static inline float geminiHash12(float2 p) {
        float3 p3 = fract(float3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    // Evaluates a single localized optical light beam behind frosted glass:
    // returns float2(coreIntensity, haloIntensity) so each beam has a crisp glowing core + airy Gaussian diffusion
    // and drops cleanly to 0.0 outside its radius (preserving clean negative space so lights NEVER mush together!).
    static inline float2 opticalLightBeam(
        float2 uv,
        float2 center,
        float2 haloRadius,
        float angle,
        float aspect
    ) {
        float2 d = (uv - center) * float2(aspect, 1.0);
        float cs = cos(angle);
        float sn = sin(angle);
        float2 rot = float2(d.x * cs - d.y * sn, d.x * sn + d.y * cs);

        float2 coreR = max(haloRadius * 0.46, float2(0.04));
        float2 haloR = max(haloRadius, float2(0.08));

        float2 qCore = rot / coreR;
        float2 qHalo = rot / haloR;

        float core = exp(-0.5 * dot(qCore, qCore));
        float halo = exp(-0.5 * dot(qHalo, qHalo));
        return float2(core, halo);
    }

    fragment float4 geminiDynamicLightFragment(
        VertexOut in [[stage_in]],
        constant float *u [[buffer(0)]]
    ) {
        float2 safeSize = max(float2(u[0], u[1]), float2(1.0));
        float rawTime = u[2];
        float activeBlend = u[3];
        float synthesisShimmer = u[4];
        float failureBlend = u[5];
        float isDark = u[6];
        float poisedCharge = u[7];
        float gentleRipple = u[8];

        float2 uv = in.position.xy / safeSize;
        float aspect = clamp(safeSize.x / safeSize.y, 0.45, 2.20);

        // 1. Pure, Clean, Quiet Negative-Space Canvas (Center stage stays crisp and unpolluted!)
        float3 darkCanvasTop = float3(0.014, 0.015, 0.026); // #040407 Deep Obsidian
        float3 darkCanvasBot = float3(0.018, 0.020, 0.036); // #050509
        float3 lightCanvasTop = float3(0.980, 0.984, 0.996); // #FAFBFD Pure Porcelain
        float3 lightCanvasBot = float3(0.964, 0.970, 0.988); // #F6F7FC

        float3 idleDark  = float3(0.035, 0.036, 0.045);
        float3 idleLight = float3(0.966, 0.969, 0.978);

        float engage = saturate(max(max(activeBlend, poisedCharge * 0.70), max(synthesisShimmer * 0.85, failureBlend)));
        float3 activeCanvas = mix(
            mix(lightCanvasTop, lightCanvasBot, uv.y),
            mix(darkCanvasTop, darkCanvasBot, uv.y),
            isDark
        );
        float3 canvas = mix(mix(idleLight, idleDark, isDark), activeCanvas, engage);

        if (engage < 0.002 && gentleRipple <= 0.001) {
            return float4(canvas, 1.0);
        }

        // Smooth, organic breathing time modulation for living light drift
        float speed = 0.42 + 0.22 * saturate(synthesisShimmer + poisedCharge);
        float t = rawTime * speed + 0.18 * sin(rawTime * 0.35);

        // 2. Four Distinct, Spatially Separated Moving Light Emitters
        // Kept in well-separated orbital quadrants so there is ALWAYS clean unlit space between them!

        // Beam 1 (Upper-Left / Top Rim Glide): Electric Gemini Sapphire Blue Light
        float2 p1 = float2(
            0.22 + 0.18 * sin(t * 0.78),
            0.12 + 0.09 * cos(t * 0.62)
        );
        // Beam 2 (Upper-Right / Right Rim Glide): Crisp Luminous Ice-Cyan Light
        float2 p2 = float2(
            0.80 + 0.15 * cos(t * 0.71 + 0.9),
            0.24 + 0.16 * sin(t * 0.56 + 0.4)
        );
        // Beam 3 (Lower-Left / Bottom Rim Glide): Royal Periwinkle-Violet Light
        float2 p3 = float2(
            0.20 + 0.16 * cos(t * 0.64 + 2.2),
            0.86 + 0.09 * sin(t * 0.72 + 1.1)
        );
        // Beam 4 (Lower-Right / Bottom-Side Glide): Subtle Warm Rose-Orchid Accent Light
        float2 p4 = float2(
            0.78 + 0.17 * sin(t * 0.67 + 1.6),
            0.84 + 0.10 * cos(t * 0.58 + 2.5)
        );

        // Individual breathing intensity modulation (lights gently brighten and dim independently like living fireflies/prisms!)
        float breathe1 = 0.78 + 0.22 * sin(rawTime * 0.95 + 0.2);
        float breathe2 = 0.76 + 0.24 * cos(rawTime * 0.82 + 1.7);
        float breathe3 = 0.78 + 0.22 * sin(rawTime * 0.88 + 3.1);
        float breathe4 = 0.68 + 0.24 * cos(rawTime * 0.76 + 4.4);

        float2 b1 = opticalLightBeam(uv, p1, float2(0.32, 0.21),  0.32 * sin(t * 0.45), aspect) * breathe1;
        float2 b2 = opticalLightBeam(uv, p2, float2(0.28, 0.22), -0.36 * cos(t * 0.40), aspect) * breathe2;
        float2 b3 = opticalLightBeam(uv, p3, float2(0.34, 0.22), -0.28 * sin(t * 0.42), aspect) * breathe3;
        float2 b4 = opticalLightBeam(uv, p4, float2(0.29, 0.20),  0.30 * cos(t * 0.38), aspect) * breathe4;

        // Subtle 5th focal breathing rim light softly behind the orb ONLY while connecting / synthesizing
        float2 orbCenter = (aspect > 1.28) ? float2(0.30, 0.40) : float2(0.50, 0.36);
        float2 bFocus = opticalLightBeam(uv, orbCenter, float2(0.22, 0.22), 0.0, aspect)
                      * saturate(poisedCharge * 0.75 + synthesisShimmer * 0.55);

        // 3. Pure Optical Light Colors (Crisp, clean chromatic beams — zero muddy yellow/brown!)
        float3 colSapphire = (isDark > 0.5) ? float3(0.14, 0.46, 1.00) : float3(0.22, 0.54, 1.00);
        float3 colIceCyan  = (isDark > 0.5) ? float3(0.08, 0.78, 1.00) : float3(0.14, 0.74, 0.99);
        float3 colViolet   = (isDark > 0.5) ? float3(0.48, 0.34, 1.00) : float3(0.54, 0.42, 0.99);
        float3 colRose     = (isDark > 0.5) ? float3(0.92, 0.34, 0.68) : float3(0.94, 0.46, 0.74);

        if (failureBlend > 0.004) {
            float fb = saturate(failureBlend);
            colSapphire = mix(colSapphire, float3(0.92, 0.12, 0.28), fb);
            colIceCyan  = mix(colIceCyan,  float3(0.98, 0.34, 0.26), fb);
            colViolet   = mix(colViolet,   float3(0.86, 0.10, 0.36), fb);
            colRose     = mix(colRose,     float3(0.98, 0.42, 0.32), fb);
        }

        // True Optical Emission: Each beam adds its own localized light + subtle white-hot core highlight!
        float3 whiteCore = float3(0.90, 0.96, 1.00);

        float3 emit1 = mix(colSapphire, whiteCore, b1.x * 0.34) * (b1.y * 0.72 + b1.x * 0.45);
        float3 emit2 = mix(colIceCyan,  whiteCore, b2.x * 0.38) * (b2.y * 0.68 + b2.x * 0.44);
        float3 emit3 = mix(colViolet,   whiteCore, b3.x * 0.28) * (b3.y * 0.70 + b3.x * 0.40);
        float3 emit4 = mix(colRose,     whiteCore, b4.x * 0.26) * (b4.y * 0.54 + b4.x * 0.32);
        float3 emitFocus = mix(colSapphire, colIceCyan, 0.5 + 0.5 * sin(rawTime * 2.2)) * (bFocus.y * 0.55 + bFocus.x * 0.35);

        // Whisper-subtle, understated light breath on connection success (NO exaggerated screen distortion!)
        float3 rippleLight = float3(0.0);
        if (gentleRipple > 0.001 && gentleRipple < 0.999) {
            float2 rVec = (uv - orbCenter) * float2(aspect, 1.0);
            float rDist = length(rVec);
            float ringCenter = 0.12 + 0.72 * (1.0 - pow(1.0 - gentleRipple, 2.3));
            float ringBell = exp(-0.5 * pow((rDist - ringCenter) / 0.075, 2.0));
            float ringFade = pow(max(0.0, 1.0 - gentleRipple), 1.85);
            rippleLight = mix(colIceCyan, whiteCore, 0.55) * (ringBell * ringFade * 0.18);
        }

        float3 totalLight = (emit1 + emit2 + emit3 + emit4) * saturate(max(activeBlend, failureBlend))
                          + emitFocus
                          + rippleLight;

        // 4. Restrained, Translucent Output (Dark Mode kept dark & atmospheric; Light Mode kept airy & crystalline)
        float3 finalRGB;
        if (isDark > 0.5) {
            float3 glow = totalLight * 0.32;
            glow = glow / (1.0 + glow * 0.45);
            finalRGB = canvas + glow;
        } else {
            // Optical screen-blend light over crisp porcelain so lights look luminous, never muddy!
            float lightStrength = saturate(max(totalLight.r, max(totalLight.g, totalLight.b)) * 0.28);
            float3 normBeam = totalLight / max(0.001, max(totalLight.r, max(totalLight.g, totalLight.b)));
            float3 luminousTint = mix(float3(1.0), normBeam, 0.78);
            finalRGB = mix(canvas, luminousTint, lightStrength);
        }

        float dither = geminiHash12(in.position.xy + fract(rawTime) * 97.0) - 0.5;
        finalRGB += dither * (1.2 / 255.0);

        return float4(saturate(finalRGB), 1.0);
    }
    """
}

// MARK: - Frame-Driven Metal Coordinator (Smooth Light Breathing + Auto-Pause at Idle)

@MainActor
private final class GeminiMetalRenderer: NSObject, MTKViewDelegate {
    var targetStatus: SuperRayConnectionStatus = .disconnected
    var targetSynthesizing: Bool = false
    var targetIsDark: Bool = false
    var reduceMotion: Bool = false

    private var currentActive: Float = 0.0
    private var currentSynthesis: Float = 0.0
    private var currentFailure: Float = 0.0
    private var currentDark: Float = 0.0
    private var currentPoisedCharge: Float = 0.0

    private var gentleRippleProgress: Float = 0.0
    private let gentleRippleDuration: Float = 1.25

    private var accumulatedTime: Float = 0.0
    private var lastFrameTimestamp: CFTimeInterval?
    private var previousStatus: SuperRayConnectionStatus = .disconnected

    func syncTargets(
        status: SuperRayConnectionStatus,
        isSynthesizing: Bool,
        isDark: Bool,
        reduceMotion: Bool,
        on view: MTKView
    ) {
        if previousStatus != .connected && status == .connected && !reduceMotion {
            gentleRippleProgress = 0.003
        }
        previousStatus = status

        let darkFloat: Float = isDark ? 1.0 : 0.0
        if lastFrameTimestamp == nil {
            currentDark = darkFloat
            currentActive = status == .connected ? 1.0 : 0.0
            currentFailure = status == .failed ? 1.0 : 0.0
            currentPoisedCharge = status == .connecting ? 1.0 : 0.0
            currentSynthesis = isSynthesizing ? 1.0 : 0.0
        }

        self.targetStatus = status
        self.targetSynthesizing = isSynthesizing
        self.targetIsDark = isDark
        self.reduceMotion = reduceMotion

        let shouldAnimate = !reduceMotion && (
            status != .disconnected ||
            isSynthesizing ||
            gentleRippleProgress > 0.001 ||
            currentActive > 0.005 ||
            currentPoisedCharge > 0.005 ||
            currentSynthesis > 0.005 ||
            currentFailure > 0.005 ||
            abs(currentDark - darkFloat) > 0.005
        )

        if shouldAnimate {
            if view.isPaused {
                lastFrameTimestamp = nil
                view.enableSetNeedsDisplay = false
                view.isPaused = false
            }
        } else {
            view.isPaused = true
            view.enableSetNeedsDisplay = true
            #if os(macOS)
            view.needsDisplay = true
            #else
            view.setNeedsDisplay()
            #endif
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        if view.isPaused {
            #if os(macOS)
            view.needsDisplay = true
            #else
            view.setNeedsDisplay()
            #endif
        }
    }

    func draw(in view: MTKView) {
        guard let pipeline = GeminiMetalPipeline.shared,
              let drawable = view.currentDrawable,
              let passDesc = view.currentRenderPassDescriptor,
              let cmdBuf = pipeline.commandQueue.makeCommandBuffer() else {
            return
        }

        let now = CACurrentMediaTime()
        let dt: Float
        if let last = lastFrameTimestamp {
            dt = Float(min(0.1, max(0.0, now - last)))
        } else {
            dt = 1.0 / 60.0
        }
        lastFrameTimestamp = now

        if !reduceMotion {
            accumulatedTime += dt
            if accumulatedTime > 10_000 {
                accumulatedTime -= 10_000
            }
        }

        if gentleRippleProgress > 0.0 {
            gentleRippleProgress += dt / gentleRippleDuration
            if gentleRippleProgress >= 1.0 {
                gentleRippleProgress = 0.0
            }
        }

        let goalPoised: Float = targetStatus == .connecting ? 1.0 : 0.0
        let goalActive: Float = targetStatus == .connected ? 1.0 : 0.0
        let goalFail: Float = targetStatus == .failed ? 1.0 : 0.0
        let goalSynth: Float = (targetSynthesizing || targetStatus == .disconnecting) ? 1.0 : 0.0
        let goalDark: Float = targetIsDark ? 1.0 : 0.0

        if reduceMotion {
            currentActive = goalActive
            currentFailure = goalFail
            currentSynthesis = goalSynth
            currentPoisedCharge = 0.0
            currentDark = goalDark
            gentleRippleProgress = 0.0
        } else {
            let k = 1.0 - exp(-dt * 3.6)
            currentActive += (goalActive - currentActive) * k
            currentFailure += (goalFail - currentFailure) * k
            currentSynthesis += (goalSynth - currentSynthesis) * k
            currentPoisedCharge += (goalPoised - currentPoisedCharge) * (1.0 - exp(-dt * 6.0))
            currentDark += (goalDark - currentDark) * (1.0 - exp(-dt * 5.5))
        }

        let dSize = view.drawableSize
        var uniforms: [Float] = [
            Float(max(1.0, dSize.width)),
            Float(max(1.0, dSize.height)),
            reduceMotion ? 1.4 : accumulatedTime,
            currentActive,
            currentSynthesis,
            currentFailure,
            currentDark,
            currentPoisedCharge,
            gentleRippleProgress,
        ]

        passDesc.colorAttachments[0].loadAction = .dontCare
        passDesc.colorAttachments[0].storeAction = .store

        if let encoder = cmdBuf.makeRenderCommandEncoder(descriptor: passDesc) {
            encoder.setRenderPipelineState(pipeline.pipelineState)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Float>.stride * uniforms.count, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }

        cmdBuf.present(drawable)
        cmdBuf.commit()

        let settledIdle = targetStatus == .disconnected
            && !targetSynthesizing
            && gentleRippleProgress <= 0.001
            && currentActive < 0.002
            && currentPoisedCharge < 0.002
            && currentSynthesis < 0.002
            && currentFailure < 0.002
            && abs(currentDark - goalDark) < 0.003

        if settledIdle && !view.isPaused {
            view.isPaused = true
            view.enableSetNeedsDisplay = true
            lastFrameTimestamp = nil
        }
    }
}

// MARK: - Platform Hit-Transparent MTKView Representable

#if os(macOS)
private final class PassthroughMTKView: MTKView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

private struct GeminiPlatformMTKRepresentable: NSViewRepresentable {
    let status: SuperRayConnectionStatus
    let isSynthesizing: Bool
    let isDark: Bool
    let reduceMotion: Bool

    func makeCoordinator() -> GeminiMetalRenderer {
        GeminiMetalRenderer()
    }

    func makeNSView(context: Context) -> PassthroughMTKView {
        let mtkView = PassthroughMTKView(frame: .zero, device: GeminiMetalPipeline.shared?.device)
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.framebufferOnly = true
        mtkView.preferredFramesPerSecond = 30
        mtkView.autoResizeDrawable = true
        mtkView.layer?.isOpaque = true
        mtkView.delegate = context.coordinator
        context.coordinator.syncTargets(
            status: status,
            isSynthesizing: isSynthesizing,
            isDark: isDark,
            reduceMotion: reduceMotion,
            on: mtkView
        )
        return mtkView
    }

    func updateNSView(_ nsView: PassthroughMTKView, context: Context) {
        context.coordinator.syncTargets(
            status: status,
            isSynthesizing: isSynthesizing,
            isDark: isDark,
            reduceMotion: reduceMotion,
            on: nsView
        )
    }
}
#else
private struct GeminiPlatformMTKRepresentable: UIViewRepresentable {
    let status: SuperRayConnectionStatus
    let isSynthesizing: Bool
    let isDark: Bool
    let reduceMotion: Bool

    func makeCoordinator() -> GeminiMetalRenderer {
        GeminiMetalRenderer()
    }

    func makeUIView(context: Context) -> MTKView {
        let mtkView = MTKView(frame: .zero, device: GeminiMetalPipeline.shared?.device)
        mtkView.isUserInteractionEnabled = false
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.framebufferOnly = true
        mtkView.preferredFramesPerSecond = 60
        mtkView.autoResizeDrawable = true
        mtkView.isOpaque = true
        mtkView.delegate = context.coordinator
        context.coordinator.syncTargets(
            status: status,
            isSynthesizing: isSynthesizing,
            isDark: isDark,
            reduceMotion: reduceMotion,
            on: mtkView
        )
        return mtkView
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.syncTargets(
            status: status,
            isSynthesizing: isSynthesizing,
            isDark: isDark,
            reduceMotion: reduceMotion,
            on: uiView
        )
    }
}
#endif
