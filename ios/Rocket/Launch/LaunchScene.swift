import ImageIO
import Metal
import QuartzCore
import simd

/// What every launch shader gets. All fours, in the same order as `U` in Launch.metal.
private struct LaunchUniforms {
    var a = SIMD4<Float>.zero, b = SIMD4<Float>.zero, c = SIMD4<Float>.zero
    var sun = SIMD4<Float>.zero, fwd = SIMD4<Float>.zero, up = SIMD4<Float>.zero
    var clouds = SIMD4<Float>.zero, cells = SIMD4<Float>.zero, nearD = SIMD4<Float>.zero, farD = SIMD4<Float>.zero, groundD = SIMD4<Float>.zero
    var ship = SIMD4<Float>.zero, body = SIMD4<Float>.zero, vacT = SIMD4<Float>.zero, e = SIMD4<Float>.zero, f = SIMD4<Float>.zero
    var w0 = SIMD4<Float>.zero, w1 = SIMD4<Float>.zero, w2 = SIMD4<Float>.zero, w3 = SIMD4<Float>.zero, w4 = SIMD4<Float>.zero
}

/// Draws the launch with Metal: sky, sea, land and clouds first, then the fire, the stars and the ship, then the glow.
/// Used from one thread at a time.
final class LaunchScene {
    enum Failure: Error { case noMetal, missing(String) }

    // How the scenery files are laid out (they're written by ios/tools/launch-pack.mjs).
    private static let clouds = (low: 0.85, high: 4.85)
    private static let near = Volume(x: 384, z: 336, y: 112, from: 0.3, to: 16), far = Volume(x: 384, z: 480, y: 40, from: 14, to: 800)
    private static let ground = (w: 1024, h: 1536, from: 30.0, to: 7000.0)
    private static let shipSize = (w: 614, h: 1180), wordSize = (w: 1320, h: 2868), starCount = 7600
    private struct Volume { var x, z, y: Int; var from, to: Double }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let world, smoke, plume, back, star, ship, over, down, up, final: MTLRenderPipelineState
    private let nearT, farT, nearMap, farMap, noise, groundT, layerT, airT, wordT: MTLTexture
    private let shipT: [MTLTexture]
    private let stars: MTLBuffer
    private var targets: [String: MTLTexture] = [:]
    private var frame = 0
    /// How finely the clouds are drawn, as a share of the screen's own sharpness.
    var quality = 0.42

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let lib = device.makeDefaultLibrary() else { throw Failure.noMetal }
        self.device = device
        self.queue = queue

        enum Mix { case none, over, add }
        func pipe(_ v: String, _ f: String, _ mix: Mix = .none, _ format: MTLPixelFormat = .rgba16Float, count: Int = 1) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: v)
            d.fragmentFunction = lib.makeFunction(name: f)
            for i in 0..<count {
                let c = d.colorAttachments[i]!
                c.pixelFormat = format
                guard mix != .none else { continue }
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .one
                c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = mix == .add ? .one : .oneMinusSourceAlpha
                c.destinationAlphaBlendFactor = mix == .add ? .one : .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        world = try pipe("launchFull", "launchWorld", count: 2)
        smoke = try pipe("launchFxV", "launchFxF", .over)
        plume = try pipe("launchPlumeV", "launchPlumeF", .over)
        back = try pipe("launchFull", "launchBack")
        star = try pipe("launchStarV", "launchStarF", .add)
        ship = try pipe("launchShipV", "launchShipF", .over)
        over = try pipe("launchFull", "launchOver", .over)
        down = try pipe("launchFull", "launchDown")
        up = try pipe("launchFull", "launchUp", .add)
        final = try pipe("launchFull", "launchFinal", .none, .bgra8Unorm)

        // Unpack everything side by side, then hand it to the graphics chip in one go.
        let names = ["near", "far", "near-map", "far-map", "noise", "ground", "layer", "word", "air", "stars", "ship-alpha", "ship-sun", "ship-sky", "ship-earth", "ship-rim", "ship-engine"]
        let box = Box(count: names.count)
        DispatchQueue.concurrentPerform(iterations: names.count) { i in
            box.set(i, i < 11 ? Self.numbers(names[i]) : Self.picture(names[i]))
        }
        func data(_ n: String) throws -> Data { guard let d = box.items[names.firstIndex(of: n)!] else { throw Failure.missing(n) }; return d }
        guard let cmd = queue.makeCommandBuffer(), let blit = cmd.makeBlitCommandEncoder() else { throw Failure.noMetal }
        func texture(_ n: String, _ format: MTLPixelFormat, _ w: Int, _ h: Int, _ d: Int = 1, bytes: Int, mips: Bool = false) throws -> MTLTexture {
            let raw = try data(n)
            guard raw.count == w * h * d * bytes else { throw Failure.missing(n) }
            let t = MTLTextureDescriptor()
            t.textureType = d > 1 ? .type3D : .type2D
            t.pixelFormat = format
            t.width = w; t.height = h; t.depth = d
            t.mipmapLevelCount = mips ? Int(log2(Double(max(w, h)))) + 1 : 1
            t.storageMode = .private
            t.usage = .shaderRead
            guard let out = device.makeTexture(descriptor: t), let buf = raw.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: raw.count, options: .storageModeShared) }) else { throw Failure.noMetal }
            blit.copy(from: buf, sourceOffset: 0, sourceBytesPerRow: w * bytes, sourceBytesPerImage: w * h * bytes, sourceSize: MTLSize(width: w, height: h, depth: d),
                      to: out, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
            if mips { blit.generateMipmaps(for: out) }
            return out
        }
        let n = Self.near, f = Self.far
        func blocks(_ v: Int) -> Int { (v + 7) / 8 }
        nearT = try texture("near", .rg8Unorm, n.x, n.z, n.y, bytes: 2)
        farT = try texture("far", .rg8Unorm, f.x, f.z, f.y, bytes: 2)
        nearMap = try texture("near-map", .r8Unorm, blocks(n.x), blocks(n.z), blocks(n.y), bytes: 1)
        farMap = try texture("far-map", .r8Unorm, blocks(f.x), blocks(f.z), blocks(f.y), bytes: 1)
        noise = try texture("noise", .rg8Unorm, 64, 64, 64, bytes: 2)
        groundT = try texture("ground", .rgba8Unorm, Self.ground.w, Self.ground.h, bytes: 4, mips: true)
        layerT = try texture("layer", .rgba8Unorm, Self.ground.w, Self.ground.h, bytes: 4, mips: true)
        wordT = try texture("word", .r8Unorm, Self.wordSize.w, Self.wordSize.h, bytes: 1, mips: true)
        airT = try texture("air", .rgba16Float, 256, 128, bytes: 8)
        shipT = try [texture("ship-alpha", .r8Unorm, Self.shipSize.w, Self.shipSize.h, bytes: 1, mips: true)]
            + ["sun", "sky", "earth", "rim", "engine"].map { try texture("ship-" + $0, .rgba8Unorm, Self.shipSize.w, Self.shipSize.h, bytes: 4, mips: true) }
        let s = try data("stars")
        guard s.count == Self.starCount * 32, let sb = s.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: s.count, options: .storageModeShared) }) else { throw Failure.missing("stars") }
        stars = sb
        blit.endEncoding()
        cmd.commit()
    }

    // MARK: Files

    private final class Box: @unchecked Sendable {
        private(set) var items: [Data?]
        private let lock = NSLock()
        init(count: Int) { items = Array(repeating: nil, count: count) }
        func set(_ i: Int, _ d: Data?) { lock.lock(); items[i] = d; lock.unlock() }
    }

    private static func numbers(_ name: String) -> Data? {
        guard let u = Bundle.main.url(forResource: "launch-" + name, withExtension: "bin"), let d = try? Data(contentsOf: u) else { return nil }
        return (try? (d as NSData).decompressed(using: .zlib)) as Data?
    }

    private static func picture(_ name: String) -> Data? {
        let (w, h) = shipSize
        guard let u = Bundle.main.url(forResource: "launch-" + name, withExtension: "jpg"), let src = CGImageSourceCreateWithURL(u as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var out = Data(count: w * h * 4)
        let ok = out.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? out : nil
    }

    private func target(_ name: String, _ w: Int, _ h: Int) -> MTLTexture? {
        let w = max(2, w), h = max(2, h)
        if let t = targets[name], t.width == w, t.height == h { return t }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .private
        targets[name] = device.makeTexture(descriptor: d)
        return targets[name]
    }

    // MARK: One frame

    /// Draws the moment `t` into `into`. `done` gets how long the graphics chip needed, in seconds.
    @discardableResult
    func draw(_ t: Double, into: MTLTexture, present: CAMetalDrawable? = nil, done: ((Double) -> Void)? = nil) -> MTLCommandBuffer? {
        let W = into.width, H = into.height, aspect = Double(W) / Double(H), s = LaunchShot(t)
        let ww = Int((Double(W) * quality).rounded()), wh = Int((Double(H) * quality).rounded())
        guard let cmd = queue.makeCommandBuffer(), let w0 = target("back", ww, wh), let w1 = target("front", ww, wh), let fx = target("fx", W / 2, H / 2), let scene = target("scene", W, H) else { return nil }
        frame += 1

        let cp = cos(s.pitch), sp = sin(s.pitch), az = -100 * Double.pi / 180, el = 32 * Double.pi / 180
        let down = (-sin(s.lean), cos(s.lean)), place = (s.x * aspect, s.y)
        let mouth = (place.0 + down.0 * 0.478 * s.len, place.1 + down.1 * 0.478 * s.len)
        func v(_ x: Double, _ y: Double, _ z: Double = 0, _ w: Double = 0) -> SIMD4<Float> { SIMD4(Float(x), Float(y), Float(z), Float(w)) }
        func span(_ d: Volume) -> SIMD4<Float> { v(d.from, 1 / log(d.to / d.from), 0, Double(d.z)) }
        var u = LaunchUniforms()
        let size = { (w: Int, h: Int) in SIMD4<Float>(Float(w), Float(h), 2.35, Float(s.vac)) }
        u.a = v(t + 50, s.alt, s.tn, aspect)
        u.c = v(s.high, s.stars, Double(W) / 1320, s.word)
        u.sun = v(sin(az) * cos(el), sin(el), cos(az) * cos(el))
        u.fwd = v(0, sp, cp)
        u.up = v(0, cp, -sp)
        u.clouds = v(Self.clouds.low, Self.clouds.high, mouth.0 / aspect, mouth.1)
        u.cells = v(Double(Self.near.z) / 8, Double(Self.near.y) / 8, Double(Self.far.z) / 8, Double(Self.far.y) / 8)
        u.nearD = span(Self.near)
        u.farD = span(Self.far)
        u.groundD = v(Self.ground.from, 1 / log(Self.ground.to / Self.ground.from), Double(Self.ground.w), Double(Self.ground.h))
        u.vacT = v(s.vac, s.vacRate, LaunchShot.burnOut.0 + 50, LaunchShot.burnOut.1 + 50)
        u.e = v(1, s.engineLight, Double(frame % 64))
        u.f = v(s.dense, 0)
        let e = 1 - s.air, fire = s.burn * s.flicker
        u.w0 = v(0.40, 0.385, 0.37)
        u.w1 = v(0.20 * s.air, 0.225 * s.air, 0.265 * s.air)
        u.w2 = v(0.34 * e, 0.38 * e, 0.42 * e)
        u.w3 = v(0.05 + 0.20 * e, 0.06 + 0.21 * e, 0.07 + 0.23 * e)
        u.w4 = v(LaunchShot.mix(0.50, 0.16, s.vac) * fire, LaunchShot.mix(0.27, 0.22, s.vac) * fire, LaunchShot.mix(0.12, 0.32, s.vac) * fire)
        let box = 1.1 * Double(Self.shipSize.w) / Double(Self.shipSize.h)

        func pass(_ out: [MTLTexture], clear: Bool = false, keep: Bool = false, _ body: (MTLRenderCommandEncoder) -> Void) {
            let d = MTLRenderPassDescriptor()
            for (i, t) in out.enumerated() {
                d.colorAttachments[i].texture = t
                d.colorAttachments[i].loadAction = keep ? .load : clear ? .clear : .dontCare
                d.colorAttachments[i].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
                d.colorAttachments[i].storeAction = .store
            }
            guard let enc = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
            body(enc)
            enc.endEncoding()
        }
        func run(_ enc: MTLRenderCommandEncoder, _ p: MTLRenderPipelineState, _ u: LaunchUniforms, _ tex: [MTLTexture], quads: Int = 0) {
            var u = u
            enc.setRenderPipelineState(p)
            enc.setVertexBytes(&u, length: MemoryLayout<LaunchUniforms>.stride, index: 0)
            enc.setFragmentBytes(&u, length: MemoryLayout<LaunchUniforms>.stride, index: 0)
            for (i, t) in tex.enumerated() { enc.setFragmentTexture(t, index: i) }
            if quads > 0 { enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: quads) }
            else { enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }
        }

        u.b = size(ww, wh)
        pass([w0, w1]) { run($0, world, u, [airT, groundT, layerT, nearT, farT, nearMap, farMap, noise]) }

        // Fire and smoke come out of the engine mouth, not the middle of the ship.
        var f = u
        f.b = size(fx.width, fx.height)
        f.ship = v(mouth.0, mouth.1, down.0, down.1)
        f.body = v(s.len, 0)
        pass([fx], clear: true) { enc in
            f.e.w = 2
            if s.dense > 0.01 { run(enc, smoke, f, [noise], quads: 150) }
            if s.burn > 0 { run(enc, plume, f, [noise], quads: 1) }
            f.e.w = 0
            if t < LaunchShot.burnOut.1 + 0.3 { run(enc, smoke, f, [noise], quads: 500) }
            f.e.w = 3
            if s.dense > 0.02 { run(enc, smoke, f, [noise], quads: 130) }
        }

        u.b = size(W, H)
        u.ship = v(place.0, place.1, down.0, down.1)
        u.body = v(s.len, box, 1.1, s.cool)
        pass([scene]) { enc in
            run(enc, back, u, [w0, wordT])
            if s.stars > 0 {
                enc.setVertexBuffer(stars, offset: 0, index: 1)
                enc.setVertexTexture(w0, index: 0)
                run(enc, star, u, [], quads: Self.starCount)
            }
            run(enc, ship, u, shipT, quads: 1)
            run(enc, over, u, [w1, fx])
        }

        // The soft glow around anything bright.
        var from = scene, levels: [MTLTexture] = []
        for i in 0..<6 {
            guard let o = target("glow\(i)", W >> (i + 1), H >> (i + 1)) else { return nil }
            u.b = size(o.width, o.height)
            u.f = v(s.dense, 1 / Double(from.width), 1 / Double(from.height), i == 0 ? 1 : 0)
            pass([o]) { run($0, self.down, u, [from]) }
            levels.append(o)
            from = o
        }
        for i in stride(from: 5, to: 0, by: -1) {
            let o = levels[i - 1]
            u.b = size(o.width, o.height)
            u.f = v(s.dense, 1 / Double(levels[i].width), 1 / Double(levels[i].height), 0.92)
            pass([o], keep: true) { run($0, up, u, [levels[i]]) }
        }
        u.b = size(W, H)
        pass([into]) { run($0, final, u, [scene, levels[0]]) }
        if let present { cmd.present(present) }
        if let done { cmd.addCompletedHandler { done(max(0, $0.gpuEndTime - $0.gpuStartTime)) } }
        cmd.commit()
        return cmd
    }
}
