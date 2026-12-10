// Shows a small internal-resolution frame on a screen-sized target with nearest-neighbour scaling, covering the target
// and centred (RideView.layout's rule), so art pixels stay square and crisp. Used by the app's Metal view and the device
// benchmark, for both the GPU renderer's output and the CPU renderer's uploaded buffer.
#if canImport(Metal)
import Metal

public final class GPUPresenter {
    let pso: MTLRenderPipelineState
    let sampler: MTLSamplerState
    public init?(device: MTLDevice, pixelFormat: MTLPixelFormat) {
        let src = """
        #include <metal_stdlib>
        using namespace metal;
        struct O { float4 pos [[position]]; float2 uv; };
        vertex O pv(uint vid [[vertex_id]], constant float4 &k [[buffer(0)]]) {
            float2 p = float2(float((vid << 1) & 2), float(vid & 2));
            O o; o.pos = float4(p * 2.0 - 1.0, 0, 1);
            float2 uv = float2(p.x, 1.0 - p.y);
            o.uv = (uv - 0.5) * k.xy + 0.5;
            return o;
        }
        fragment float4 pf(O in [[stage_in]], texture2d<float> t [[texture(0)]], sampler s [[sampler(0)]]) {
            return float4(t.sample(s, in.uv).rgb, 1);
        }
        """
        guard let lib = try? device.makeLibrary(source: src, options: nil) else { return nil }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "pv"); d.fragmentFunction = lib.makeFunction(name: "pf")
        d.colorAttachments[0].pixelFormat = pixelFormat
        guard let p = try? device.makeRenderPipelineState(descriptor: d) else { return nil }
        let sd = MTLSamplerDescriptor(); sd.minFilter = .nearest; sd.magFilter = .nearest
        sd.sAddressMode = .clampToEdge; sd.tAddressMode = .clampToEdge
        guard let s = device.makeSamplerState(descriptor: sd) else { return nil }
        pso = p; sampler = s
    }

    /// Encodes `source` scaled to cover `target` (a drawable's texture) into cb.
    public func encode(_ source: MTLTexture, to target: MTLTexture, in cb: MTLCommandBuffer) {
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target; rp.colorAttachments[0].loadAction = .dontCare; rp.colorAttachments[0].storeAction = .store
        guard let e = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        // cover: the source's aspect fills the target; the overflowing axis is cropped
        let sw = Double(source.width), sh = Double(source.height), tw = Double(target.width), th = Double(target.height)
        let k = max(tw / sw, th / sh)
        var kk = SIMD4<Float>(Float(tw / (sw * k)), Float(th / (sh * k)), 0, 0)
        e.setRenderPipelineState(pso)
        e.setVertexBytes(&kk, length: MemoryLayout<SIMD4<Float>>.size, index: 0)
        e.setFragmentTexture(source, index: 0); e.setFragmentSamplerState(sampler, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }
}
#endif
