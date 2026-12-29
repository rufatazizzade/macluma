import AppKit
import Metal
import MetalKit
import QuartzCore

@MainActor
public final class MetalShaderWallpaperView: NSView, MTKViewDelegate {
    private struct Uniforms {
        var resolution: SIMD2<Float>
        var time: Float
        var speed: Float
        var presetIndex: UInt32
        var padding: UInt32 = 0
    }

    private var mtkView: MTKView?
    private var commandQueue: MTLCommandQueue?
    private var pipelineState: MTLRenderPipelineState?

    public private(set) var currentPreset: ShaderPreset = .auroraWave
    public private(set) var isMetalAvailable: Bool = false
    public private(set) var isPlaying: Bool = false

    private var speed: Float = 1.0
    private var elapsedTime: Float = 0.0
    private var lastFrameTimestamp: CFTimeInterval?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        setupMetalIfAvailable()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func layout() {
        super.layout()
        mtkView?.frame = bounds
    }

    private func setupMetalIfAvailable() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            isMetalAvailable = false
            return
        }

        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: Self.metalShaderSource, options: nil)
        } catch {
            isMetalAvailable = false
            return
        }

        guard let vertexFunction = library.makeFunction(name: "wallpaperVertex"),
              let fragmentFunction = library.makeFunction(name: "wallpaperFragment") else {
            isMetalAvailable = false
            return
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm

        let pipeline: MTLRenderPipelineState
        do {
            pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            isMetalAvailable = false
            return
        }

        let view = MTKView(frame: bounds, device: device)
        view.autoresizingMask = [.width, .height]
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.preferredFramesPerSecond = 30
        view.enableSetNeedsDisplay = false
        view.isPaused = true
        view.framebufferOnly = true
        view.delegate = self

        addSubview(view)

        self.mtkView = view
        self.commandQueue = queue
        self.pipelineState = pipeline
        self.isMetalAvailable = true
    }

    public func loadShader(_ preset: ShaderPreset, speed: Float) {
        self.currentPreset = preset
        self.speed = max(0.1, speed)
        // Render one frame if paused so the newly selected shader is visible immediately
        if !isPlaying, let mtkView {
            mtkView.draw()
        }
    }

    public func updateSpeed(_ speed: Float) {
        self.speed = max(0.1, speed)
    }

    public func setPlaying(_ playing: Bool) {
        self.isPlaying = playing
        guard let mtkView else { return }

        if playing {
            lastFrameTimestamp = CACurrentMediaTime()
            mtkView.isPaused = false
        } else {
            mtkView.isPaused = true
            lastFrameTimestamp = nil
        }
    }

    public func clearShader() {
        setPlaying(false)
    }

    // MARK: - MTKViewDelegate

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // Resolution uniform is read dynamically from drawableSize on each draw pass.
    }

    public func draw(in view: MTKView) {
        guard let pipelineState,
              let commandQueue,
              let renderPassDescriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor) else {
            return
        }

        let now = CACurrentMediaTime()
        if isPlaying {
            if let last = lastFrameTimestamp {
                let dt = Float(min(max(now - last, 0.0), 0.1))
                elapsedTime += dt * speed
            }
            lastFrameTimestamp = now
        }

        let width = max(Float(view.drawableSize.width), 1.0)
        let height = max(Float(view.drawableSize.height), 1.0)
        var uniforms = Uniforms(
            resolution: SIMD2<Float>(width, height),
            time: elapsedTime,
            speed: speed,
            presetIndex: currentPreset.presetIndex
        )

        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: - Inline Metal Shading Language Source

    public static let metalShaderSource: String = """
    #include <metal_stdlib>
    using namespace metal;

    struct VertexOut {
        float4 position [[position]];
        float2 uv;
    };

    struct Uniforms {
        float2 resolution;
        float time;
        float speed;
        uint presetIndex;
        uint padding;
    };

    vertex VertexOut wallpaperVertex(uint vid [[vertex_id]]) {
        float2 positions[3] = {
            float2(-1.0, -1.0),
            float2( 3.0, -1.0),
            float2(-1.0,  3.0)
        };
        VertexOut out;
        out.position = float4(positions[vid], 0.0, 1.0);
        out.uv = positions[vid] * 0.5 + 0.5;
        return out;
    }

    static float hash21(float2 p) {
        p = fract(p * float2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    static float valueNoise(float2 p) {
        float2 i = floor(p);
        float2 f = fract(p);
        float2 u = f * f * (3.0 - 2.0 * f);
        float a = hash21(i);
        float b = hash21(i + float2(1.0, 0.0));
        float c = hash21(i + float2(0.0, 1.0));
        float d = hash21(i + float2(1.0, 1.0));
        return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
    }

    static float fbm(float2 p) {
        float v = 0.0;
        float a = 0.5;
        float2x2 rot = float2x2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 4; ++i) {
            v += a * valueNoise(p);
            p = rot * p * 2.02 + float2(17.1, 31.7);
            a *= 0.5;
        }
        return v;
    }

    // Preset 0: Aurora Wave
    static float3 renderAuroraWave(float2 uv, float aspect, float t) {
        float2 p = float2((uv.x - 0.5) * aspect, uv.y);
        float3 skyBottom = float3(0.02, 0.05, 0.11);
        float3 skyTop = float3(0.04, 0.08, 0.18);
        float3 col = mix(skyBottom, skyTop, clamp(uv.y, 0.0, 1.0));

        float3 aurora = float3(0.0);
        for (int i = 0; i < 3; ++i) {
            float fi = float(i);
            float phase = t * (0.28 + fi * 0.09) + fi * 2.1;
            float wave = 0.42 + 0.14 * sin(p.x * (1.7 + fi * 0.55) + phase)
                              + 0.07 * sin(p.x * 3.4 - phase * 1.3);
            float n = fbm(float2(p.x * 2.2 + t * 0.14, p.y * 1.5 - fi * 1.7));
            float dist = abs(p.y - (wave + (n - 0.5) * 0.16));
            float ribbon = exp(-dist * (7.5 - fi * 1.2)) * (0.55 + 0.45 * n);
            float verticalFade = smoothstep(0.05, 0.35, uv.y) * smoothstep(1.05, 0.55, uv.y);

            float3 c1 = float3(0.08, 0.86, 0.64);
            float3 c2 = float3(0.22, 0.52, 0.96);
            float3 c3 = float3(0.56, 0.24, 0.88);
            float3 tint = mix(mix(c1, c2, clamp(uv.y * 1.2 - 0.1, 0.0, 1.0)), c3, fi * 0.38);

            aurora += tint * ribbon * verticalFade * (0.62 - fi * 0.12);
        }

        col += aurora;
        return col;
    }

    // Preset 1: Midnight Gradient
    static float3 renderMidnightGradient(float2 uv, float aspect, float t) {
        float2 p = float2((uv.x - 0.5) * aspect, uv.y - 0.5);

        float2 c1 = float2(0.45 * sin(t * 0.23), 0.32 * cos(t * 0.19));
        float2 c2 = float2(0.50 * cos(t * 0.17 + 1.8), 0.35 * sin(t * 0.21 + 0.9));
        float2 c3 = float2(0.38 * sin(t * 0.13 + 3.4), 0.40 * cos(t * 0.25 + 2.2));

        float w1 = exp(-dot(p - c1, p - c1) * 1.6);
        float w2 = exp(-dot(p - c2, p - c2) * 1.4);
        float w3 = exp(-dot(p - c3, p - c3) * 1.9);

        float3 base = float3(0.03, 0.04, 0.11);
        float3 indigo = float3(0.18, 0.14, 0.44);
        float3 violet = float3(0.36, 0.16, 0.52);
        float3 sapphire = float3(0.08, 0.34, 0.58);

        float grain = fbm(p * 2.4 + float2(t * 0.08, -t * 0.06));
        float3 col = base
            + indigo * w1 * 0.85
            + violet * w2 * 0.72
            + sapphire * w3 * 0.78
            + float3(0.06, 0.08, 0.16) * grain;

        return col;
    }

    // Preset 2: Solar Drift
    static float3 renderSolarDrift(float2 uv, float aspect, float t) {
        float2 p = float2((uv.x - 0.5) * aspect, uv.y - 0.5) * 1.6;
        float2 warp = float2(
            fbm(p + float2(t * 0.12, -t * 0.09)),
            fbm(p + float2(-t * 0.10, t * 0.14) + float2(5.2, 1.3))
        );
        float field = fbm(p + warp * 1.65 + float2(t * 0.06, 0.0));

        float3 deep = float3(0.11, 0.03, 0.08);
        float3 crimson = float3(0.58, 0.11, 0.16);
        float3 ember = float3(0.92, 0.38, 0.12);
        float3 gold = float3(1.00, 0.78, 0.32);

        float3 col = mix(deep, crimson, smoothstep(0.15, 0.48, field));
        col = mix(col, ember, smoothstep(0.42, 0.70, field));
        col = mix(col, gold, smoothstep(0.66, 0.92, field) * 0.85);

        float sunGlow = exp(-dot(p - float2(0.25 * sin(t * 0.15), 0.15 * cos(t * 0.18)),
                                 p - float2(0.25 * sin(t * 0.15), 0.15 * cos(t * 0.18))) * 1.1);
        col += float3(0.25, 0.12, 0.04) * sunGlow;
        return col;
    }

    // Preset 3: Ocean Pulse
    static float3 renderOceanPulse(float2 uv, float aspect, float t) {
        float2 p = float2((uv.x - 0.5) * aspect, uv.y - 0.5);
        float dist = length(p);

        float wave1 = sin(p.x * 5.0 + t * 0.75 + sin(p.y * 3.5 - t * 0.5));
        float wave2 = cos(p.y * 4.5 - t * 0.65 + cos(p.x * 3.2 + t * 0.4));
        float radial = sin(dist * 9.0 - t * 1.25) * exp(-dist * 1.2);
        float caustic = fbm(p * 3.2 + float2(t * 0.15, -t * 0.12));

        float energy = 0.5 + 0.25 * wave1 + 0.25 * wave2 + 0.35 * radial;
        float glow = smoothstep(0.35, 1.05, energy * 0.65 + caustic * 0.55);

        float3 abyss = float3(0.01, 0.05, 0.13);
        float3 deepTeal = float3(0.03, 0.28, 0.46);
        float3 cyan = float3(0.08, 0.74, 0.76);
        float3 foam = float3(0.42, 0.94, 0.92);

        float3 col = mix(abyss, deepTeal, clamp(uv.y * 0.65 + caustic * 0.55, 0.0, 1.0));
        col = mix(col, cyan, glow * 0.78);
        col += foam * pow(glow, 3.0) * 0.35;
        return col;
    }

    fragment float4 wallpaperFragment(VertexOut in [[stage_in]],
                                      constant Uniforms& u [[buffer(0)]]) {
        float2 uv = in.uv;
        float aspect = u.resolution.x / max(u.resolution.y, 1.0);
        float t = u.time;

        float3 color;
        switch (u.presetIndex) {
            case 0:
                color = renderAuroraWave(uv, aspect, t);
                break;
            case 1:
                color = renderMidnightGradient(uv, aspect, t);
                break;
            case 2:
                color = renderSolarDrift(uv, aspect, t);
                break;
            default:
                color = renderOceanPulse(uv, aspect, t);
                break;
        }

        // Subtle vignette for desktop readability
        float2 centered = uv - 0.5;
        float vignette = 1.0 - dot(centered, centered) * 0.38;
        color *= clamp(vignette, 0.68, 1.0);

        return float4(clamp(color, 0.0, 1.0), 1.0);
    }
    """
}
