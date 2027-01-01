// From Veylit (https://github.com/code-savan/veylit), MIT. See LICENSE.
// Living light: one light that lives in the island and shows what the Mac is
// doing. Plug in and it runs from the charger side, along the edge of the
// screen, into the island. Unplug and it runs back out. On wake or unlock the
// dark clears in one of several ways (`WakeStyle`).
//
// Rules it keeps:
//  • Nothing runs between reactions. The window, its layers and the display
//    link exist only while something is on screen.
//  • Clicks pass straight through, it never takes focus, and each reaction is
//    over in under a second and a half.
//  • Only strips along the edges are drawn for power. Waking needs the whole
//    screen, so it's drawn at one pixel per point.
//  • Reduce Motion gets a soft glow round the island instead. Low Power Mode
//    doesn't: many Macs use it whenever they're on battery, and each reaction
//    is about a second of light GPU work.
//  • A black cover goes up while the display is off or locked, so the desktop never
//    flashes first. If anything goes wrong it comes down (see `failsafe`).

import AppKit
import IOKit
import IOKit.pwr_mgt
import Metal
import QuartzCore
import SwiftUI

extension P {
    static var livingLight: Bool { bool("livingLight", true) }
    static var livingLightPower: Bool { livingLight && bool("livingLightPower", true) }
    /// Power reactions over the lock screen.
    static var livingLightLocked: Bool { livingLightPower && bool("livingLightLocked", true) }
    /// Lighting a dark screen to show them. Off unless asked for: it turns the screen on, and off again.
    static var livingLightDark: Bool { livingLightLocked && bool("livingLightDark", false) }
    static var livingLightWake: Bool { livingLight && bool("livingLightWake", true) }
    static let intensities = 0.4...1.6, speeds = [0.7, 1.0, 1.4]
    static var intensity: Double { let v = defaults.double(forKey: "intensity"); return v == 0 ? 1 : v.kept(in: intensities) }
    static var speed: Double { let v = defaults.double(forKey: "speed"); return v == 0 ? 1 : v.kept(in: 0.5...2) }
    /// Whether pulling something out is shown too.
    static var outLight: Bool { bool("outLight", true) }
    static var quietFullScreen: Bool { bool("quietFullScreen", true) }
    /// A `WakeStyle`, or "rotate" to take turns.
    static var wakeStyle: String { P.defaults.string(forKey: "wakeStyle") ?? "rotate" }
}

// MARK: - Charger side

enum ChargerSide: Float {
    case left = 0, right = 1
    /// Not sure which side: the light comes up both.
    case both = 2

    /// MacBooks whose ports are all on the left.
    static func portsOnlyOnLeft(model: String) -> Bool {
        model.hasPrefix("MacBookAir")
            || ["MacBookPro17,1", "Mac14,7",                                          // 13-inch MacBook Pro
                "Mac14,2", "Mac14,15", "Mac15,12", "Mac15,13", "Mac16,12", "Mac16,13"] // MacBook Air
                .contains(model)
    }

    static func current(on display: CGDirectDisplayID) -> ChargerSide {
        guard CGDisplayIsBuiltin(display) != 0 else { return .both }
        return portsOnlyOnLeft(model: model) || magSafeConnected ? .left : .both
    }

    private static let model: String = {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buf, &size, nil, 0)
        return String(cString: buf)
    }()

    /// MagSafe is on the left of every MacBook that has it.
    private static var magSafeConnected: Bool {
        for cls in ["AppleTCControllerType10", "AppleTCControllerType11", "AppleHPMInterfaceType10", "AppleHPMInterfaceType11"] {
            var it: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(cls), &it) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(it) }
            while case let s = IOIteratorNext(it), s != 0 {
                defer { IOObjectRelease(s) }
                func prop(_ k: String) -> Any? { IORegistryEntryCreateCFProperty(s, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
                if (prop("PortTypeDescription") as? String)?.contains("MagSafe") == true, prop("ConnectionActive") as? Bool == true { return true }
            }
        }
        return false
    }
}

// MARK: - Drawing

/// Matches `U` in the shader: floats only, same order.
struct LightUniforms {
    var t: Float = 0
    var plug: Float = 0, plugA: Float = 0, tail: Float = 420   // head position along the edge, brightness, tail length; for a battery, how much of it is left
    var hit: Float = 0, hitA: Float = 0                        // the splash as it lands on the island
    var unplug: Float = 0, unplugA: Float = 0
    var wake: Float = 1, wakeOn: Float = 0, style: Float = 0   // 0 = covers the screen, 1 = clear
    var halo: Float = 0, warm: Float = 0
    var pillX: Float = 0, pillY: Float = 0, pillW: Float = 0, pillH: Float = 0, pillR: Float = 0
    var W: Float = 0, H: Float = 0, scale: Float = 1
    var ox: Float = 0, oy: Float = 0                           // where this layer sits on the screen
    var side: Float = 0
    var peak: Float = 1                                        // brightest value the display can show; 1 is white
    var pair: Float = 0                                        // 1 while a wireless device is linking
    var usb: Float = 0, stick: Float = 0                       // 1 plugged in, -1 pulled out; CableKind, or 1 for a low battery that isn't the Mac's
    var gain: Float = Float(P.intensity)                       // how strong all the light is
    var power: Float = 0                                       // 1 low, 2 very low, 3 full, 4 full by MagSafe, 5 full by USB-C; screens: 6 leave, 7 arrive, 8 back; 9 a timer's end; focus rounds: 10 a break, 11 work; 12 a job is done, 13 it failed
    var seamX: Float = 0, seamY: Float = 0, seamL: Float = 0   // where the other screen touches this one: middle, half length
    var level: Float = 1                                       // evens the effects out, see LightScore.level
    var tint: Float = 0                                        // 1 to paint it in two colours: a by the cable, b at the far end
    var aR: Float = 0, aG: Float = 0, aB: Float = 0, bR: Float = 0, bG: Float = 0, bB: Float = 0
    var leaving: Float = 0, length: Float = 1, from: Float = 0                  // for plugins: pulled out, how long it plays, and which side the cable is; colours use that too
    var notch: Float = 1                                       // 0 on a screen without one: the light goes into the edge itself
}

final class LightRenderer: @unchecked Sendable {
    let device: MTLDevice
    let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState, bare: MTLRenderPipelineState      // with a notch, and without
    private let drawsIn: MTLPixelFormat

    /// Half floats let the brightest parts go past white on displays that can.
    static let format = MTLPixelFormat.rgba16Float
    /// Prefer the low-power GPU so Intel Macs with two don't switch for this.
    static let gpu = MTLCopyAllDevices().first(where: \.isLowPower) ?? MTLCreateSystemDefaultDevice()

    init?(format: MTLPixelFormat = LightRenderer.format) {
        guard let d = Self.gpu, let q = d.makeCommandQueue(),
              let p = try? Self.pipeline(d, Self.library(d, bare: false), "lightFragment", format),
              let b = try? Self.pipeline(d, Self.library(d, bare: true), "lightFragment", format) else { return nil }
        device = d; queue = q; pipeline = p; bare = b; drawsIn = format
    }

    private static func library(_ device: MTLDevice, bare: Bool) throws -> MTLLibrary {
        let options = MTLCompileOptions()
        options.preprocessorMacros = ["BARE": NSNumber(value: bare ? 1 : 0)]
        return try device.makeLibrary(source: source, options: options)
    }

    static func pipeline(_ device: MTLDevice, _ library: MTLLibrary, _ fragment: String, _ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "lightVertex")
        desc.fragmentFunction = library.makeFunction(name: fragment)
        desc.colorAttachments[0].pixelFormat = format
        return try device.makeRenderPipelineState(descriptor: desc)
    }

    /// `values` are a plugin's controls.
    func encode(_ u: LightUniforms, _ r: LightScore.Reaction? = nil, _ values: [Float] = [0], into texture: MTLTexture, _ buffer: MTLCommandBuffer) {
        var pipe = u.notch == 0 ? bare : pipeline
        if case .custom(let p, _)? = r, let own = p.pipelines[drawsIn] { pipe = own }
        Self.encode(u, pipe, values, into: texture, buffer)
    }

    static func encode(_ u: LightUniforms, _ pipeline: MTLRenderPipelineState, _ values: [Float], into texture: MTLTexture, _ buffer: MTLCommandBuffer) {
        var u = u
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare      // every pixel is written
        pass.colorAttachments[0].storeAction = .store
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.setRenderPipelineState(pipeline)
        e.setFragmentBytes(&u, length: MemoryLayout<LightUniforms>.stride, index: 0)
        e.setFragmentBytes(values, length: MemoryLayout<Float>.stride * values.count, index: 1)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }

    /// What Glow's own shader and every plugin start with.
    static let head = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float t,plug,plugA,tail,hit,hitA,unplug,unplugA,wake,wakeOn,style,halo,warm,pillX,pillY,pillW,pillH,pillR,W,H,scale,ox,oy,side,peak,pair,usb,stick,gain,power,seamX,seamY,seamL,level,tint,aR,aG,aB,bR,bG,bB,leaving,length,from,notch; };
    struct V { float4 p [[position]]; };
    vertex V lightVertex(uint i [[vertex_id]]) { float2 q=float2((i<<1)&2,i&2); return { float4(q*2-1,0,1) }; }

    // Paints light in someone's own colours. What was white stays white.
    static float3 dye(float3 L, float2 p, constant U& u){
      float hi=max(L.r,max(L.g,L.b)), lo=min(L.r,min(L.g,L.b)); if(u.tint<0.5||hi<1e-4) return L;
      float x=p.x/u.W, along=u.from>1.5?abs(x-0.5)*2.0:u.from>0.5?1.0-x:x;
      float3 c=mix(float3(u.aR,u.aG,u.aB),float3(u.bR,u.bG,u.bB),smoothstep(0.05,0.95,along)); c/=max(max(c.r,max(c.g,c.b)),0.05);
      return hi*mix(float3(1.0),c,smoothstep(0.0,0.5,(hi-lo)/hi)); }
    """

    /// Compiled once with BARE 0 and once with BARE 1, for a screen without a notch: as two programs, neither can change how the other looks.
    static let source = head + """


    constant float3 mint=float3(0.36,0.98,0.68), pearl=float3(0.96,0.99,1.0), sky=float3(0.42,0.70,1.0), amber=float3(1.0,0.60,0.20);

    static float hash(float n){ return fract(sin(n)*43758.5453); }
    static float n1(float x){ float i=floor(x), f=fract(x); f=f*f*(3-2*f); return mix(hash(i),hash(i+1),f); }
    static float box(float2 p, float2 b, float r){ float2 q=abs(p)-b+r; return length(max(q,0.0))+min(max(q.x,q.y),0.0)-r; }
    static float glow(float d, float w){ return exp(-abs(d)/w); }
    static float3 film(float x){ return mix(pearl, 0.5+0.5*cos(6.2832*(x+float3(0.0,0.33,0.62))), 0.72); }   // soap-bubble colours

    // Distance from the screen edge (x) and along it (y): up the side, round the corner, along the top.
    static float2 rail(float2 p, float H){
      const float r=26; float a=H-r;
      if(p.x<r&&p.y<r){ float2 v=float2(r)-p; return float2(r-length(v), a+atan2(v.y,v.x)*r); }
      float d=min(p.x,p.y), k=smoothstep(-1.0-d,1.0+d,p.x-p.y);                                   // soft join, or the glow shows a seam
      return float2(d,mix(H-p.y,a+1.5708*r+(p.x-r),k)); }

    // Specks thrown off as the head passes, drifting in from the edge as they die.
    static float specks(float2 ds, float along, float life, float drift, float seed){
      float sum=0;
      for(int k=-1;k<=1;k++){
        float id=floor(ds.y/19.0)+k, h=hash(id*1.7+seed), h2=hash(id*3.1+seed+4.0);
        float at=(id+h)*19.0, age=(along+(ds.y-at)*sign(drift))/life;
        if(h2<0.42||age<0||age>1) continue;
        float2 q=float2(ds.x-(5.0+h*10.0+age*(26.0+58.0*h2)), ds.y-at+age*abs(drift)*(h-0.3));
        float r=0.8+1.1*h; sum+=exp(-dot(q,q)/(r*r))*(1-age)*(1-age)*(0.6+0.4*sin(age*30+h*40)); }
      return sum; }

    // A bright head with three braided threads behind it. `along` above 0 is behind the head.
    static float3 current(float2 ds, float along, float tail, float t, float peak, bool warm){
      float b=max(along,0.0), k=b/tail, body=exp(-k), open=smoothstep(0.0,90.0,b);
      float ahead = along<0 ? exp(-along*along/90.0) : 1.0;
      float bow=smoothstep(-14.0,60.0,along-ds.x*1.1);                                            // glow further in trails further back
      float threads=0;
      for(int i=0;i<3;i++){
        float f=i, off=2.5+f*5.0*open+(2.0+3.2*f)*open*sin(ds.y*(0.041-0.009*f)-t*(15+5*f)+f*2.1);
        float w=0.9+0.35*f; float d=ds.x-off; threads+=(exp(-d*d/(w*w))+0.22*exp(-abs(d)/5.0))*(1.0-0.24*f); }
      float flow=0.55+0.9*n1(ds.y*0.021+t*6.0)*n1(ds.y*0.057-t*4.0+9.0);
      float2 hd=float2(ds.x-2.0,along*(along>0?0.16:0.6)); float r2=dot(hd,hd);
      float head=exp(-r2/26.0)*1.5+exp(-sqrt(r2)/13.0)*0.55;
      float3 near=warm?float3(1.0,0.72,0.34):mint, mid=warm?float3(1.0,0.42,0.14):float3(0.08,0.80,0.86), far=warm?float3(0.80,0.12,0.16):float3(0.36,0.34,1.0);
      float3 c=mix(near,mid,smoothstep(0.05,0.7,k)); c=mix(c,far,smoothstep(0.6,2.0,k+ds.x*0.008));
      float3 L=c*body*(ahead*threads*0.95+bow*flow*(0.62*exp(-ds.x/14.0)+0.26*exp(-ds.x/42.0)));
      L+=pearl*body*ahead*exp(-ds.x/1.5)*0.7*exp(-k*1.5);
      return L+mix(near,pearl,0.8)*head*peak; }

    // Wake: silk that hangs over the screen, then is drawn up through the island.
    static float4 silk(float2 q, constant U& u, float g){
      float H=u.H, live=smoothstep(0.0,0.32,g), a=mix(H*2.4,H*0.04,smoothstep(0.0,0.8,g));      // the folds' vanishing point sinks into the island
      float2 v=float2(q.x,q.y+a); float len=length(v)-a, s=atan2(v.x,v.y)*(a+H*0.5)/H;
      float reach=length(float2(max(u.pillX,u.W-u.pillX),H+a))-a;
      float lag=(n1(s*5.0+3.0)-0.5)*0.17*sin(3.1416*g);
      float phi=s*30.0+4.0*n1(s*7.0+u.t*0.5)+u.t*1.6+len*0.0022;
      float f1=sin(phi), f2=sin(phi*2.31+1.3+u.t);
      float hem=(reach+90.0)*(1.0-saturate(g+lag))+(f1*17.0+f2*6.0)*(1.0-g*0.7)*live;
      float d=hem-len, over=smoothstep(-1.2,1.2,d);
      float lit=0.5+0.5*cos(phi-0.9)+0.18*cos(phi*2.31+0.4), sat=pow(max(0.0,cos(phi*0.5+0.35+len*0.0014)),42.0);
      float up=exp(-max(d,0.0)/(H*0.30));
      float3 cloth=float3(0.010,0.014,0.030)+lit*lit*mix(float3(0.030,0.042,0.090),float3(0.16,0.22,0.42),up)*0.85;
      cloth+=sat*(0.10+0.55*up)*film(s*0.9+len*0.0011+u.t*0.25);
      float thin=(0.10+0.34*up)*saturate(lit)*live, gone=smoothstep(1.0,0.90,g);
      float3 L=cloth*over*live;
      float3 hd=abs(d+float3(-1.6,0.0,1.6));                                                      // the hem splits light a little
      L+=(exp(-hd/1.7)*1.25*u.peak+exp(-hd/9.0)*0.42*film(s*1.3-u.t*0.5)+exp(-hd/42.0)*0.20*sky)*live;
      float under=max(-d,0.0), ray=pow(0.5+0.5*sin(phi*0.5+1.0),3.0);
      L+=(1-over)*exp(-under/120.0)*ray*0.20*mix(sky,pearl,0.4)*live;
      float gi=floor(s*70.0), gx=(fract(s*70.0)-0.5)*(len+a)/70.0*H/(a+H*0.5), tw=pow(hash(gi*2.3+floor(u.t*14.0)),7.0);
      L+=pearl*tw*(exp(-abs(d)/1.5-abs(gx)/9.0)+exp(-abs(gx)/1.0-abs(d)/16.0))*1.1*u.peak*live;
      return float4(L*gone,over*(1.0-thin)*gone); }

    // Wake: a drop lands on the island and the ring clears the dark.
    static float4 ripple(float2 q, constant U& u, float g){
      float2 far=float2(max(u.pillX,u.W-u.pillX),u.H); float d=max(box(q,float2(u.pillW,u.pillH)*0.5,u.pillR),0.0);
      float an=atan2(q.x,q.y+20.0), live=smoothstep(0.0,0.05,g);
      float R=-8.0+(length(far)+150.0)*g+((n1(an*2.6+5.0+u.t)-0.5)*70.0+(n1(an*8.0-u.t*2.0+30.0)-0.5)*16.0)*smoothstep(0.0,0.35,g);
      float x=d-R, w=max(-x,0.0), o=max(x,0.0), over=smoothstep(-1.2,1.2,x), in1=1.0-over, fade=1.0-smoothstep(0.80,1.0,g);
      float wave=cos(w/mix(9.0,19.0,g)), env=exp(-w/mix(60.0,150.0,g));
      float3 rim=film(w*0.010+an*0.35-u.t*0.5);
      float3 xd=abs(x+float3(-2.2,0.0,2.2)); float3 L=exp(-xd/2.0)*1.3*u.peak;
      L+=in1*(exp(-w/15.0)*0.75*rim+pow(max(wave,0.0),5.0)*env*0.50*rim);
      L+=over*(exp(-o/16.0)*0.55*rim+exp(-o/95.0)*0.24*float3(0.22,0.42,1.0));
      float c=n1(an*22.0+u.t*3.0)*n1(o*0.03-u.t*5.0+an*4.0); L+=over*c*c*exp(-o/170.0)*0.32*sky;
      float shade=in1*pow(max(-wave,0.0),2.0)*env*0.42;
      return float4(L*live*fade,max(over,shade*fade)); }

    // Wake: first light over a horizon, with the desktop as the world below.
    static float4 sunrise(float2 p, constant U& u, float g){
      float R=u.W*1.35, hw=max(u.pillX,u.W-u.pillX), sag=R-sqrt(R*R-hw*hw), top=mix(u.H+90.0,-sag-90.0,g);
      float live=smoothstep(0.0,0.10,g), a=length(p-float2(u.pillX,top+R))-R, dx=p.x-u.pillX, o=max(a,0.0), in1=smoothstep(1.2,-1.2,a);
      float sun=exp(-dx*dx/(u.W*u.W*0.035)), wide=exp(-abs(dx)/(u.W*0.42)), rise=smoothstep(0.06,0.40,g), fade=1.0-smoothstep(0.88,1.0,g);
      float3 low=mix(sky,float3(1.0,0.66,0.34),sun*rise), deep=mix(float3(0.07,0.20,0.85),float3(0.85,0.24,0.34),sun*rise*0.75);
      float3 L=(1-in1)*wide*(exp(-o/2.2)*1.1*pearl*mix(1.0,u.peak,sun)+exp(-o/15.0)*0.80*low+exp(-o/58.0)*0.50*deep+exp(-o/190.0)*0.20*deep);
      float w=max(-a,0.0); L+=in1*wide*(exp(-w/2.0)*0.9*pearl+exp(-w/26.0)*0.30*low+exp(-w/120.0)*0.10*low);
      float2 sp=float2(dx,p.y-top+3.0); float sr=length(sp);
      L+=rise*(exp(-sr/20.0)*1.5*u.peak+exp(-sr/85.0)*0.55)*float3(1.0,0.90,0.74);
      L+=rise*exp(-abs(sp.y)/1.4)*exp(-abs(dx)/210.0)*0.75*float3(1.0,0.86,0.72);
      float an=atan2(sp.x,-sp.y); L+=rise*(1-in1)*exp(-sr/230.0)*pow(n1(an*9.0+u.t*0.8+20.0),3.0)*0.55*float3(1.0,0.74,0.50);
      float2 cell=floor(p/38.0), f=fract(p/38.0)-0.5; float h=hash(cell.x*17.3+cell.y*59.1);
      if(h>0.62){ float2 j=float2(hash(h*91.0),hash(h*47.0))*0.7-0.35; float r=length((f-j)*38.0);
        L+=(1-in1)*exp(-r*r/(0.5+h))*(h-0.55)*2.0*(0.7+0.3*sin(u.t*12+h*90))*smoothstep(40.0,200.0,o)*pearl; }
      return float4(L*live*fade,1.0-in1); }

    // The colours of the app's own mark, from left to right.
    static float3 mark(float x){
      x=saturate(x);
      float3 a=float3(0.05,0.88,0.78), b=float3(0.10,0.52,1.0), c=float3(0.50,0.28,1.0), d=float3(1.0,0.24,0.62), e=float3(1.0,0.56,0.14);
      return x<0.27?mix(a,b,x/0.27):x<0.5?mix(b,c,(x-0.27)/0.23):x<0.74?mix(c,d,(x-0.5)/0.24):mix(d,e,(x-0.74)/0.26); }

    // Wake: a soft neon frame opens from the island to the edges. Easy on the eyes: no flicker, no white, no flash.
    static float4 neon(float2 p, constant U& u, float g){
      float k=saturate(g/0.86), e=k*k*(3.0-2.0*k), live=smoothstep(0.0,0.10,g), fade=1.0-smoothstep(0.66,0.98,g);
      float2 c=mix(float2(u.pillX,u.pillY+u.pillH*0.5),float2(u.W,u.H)*0.5,e);
      float2 size=mix(float2(u.pillW,u.pillH)*0.5,float2(u.W,u.H)*0.5+40.0,e);
      if(BARE){ c.y-=30.0; size.y+=30.0; }                             // its top is out of sight from the start
      float r=min(mix(BARE?56.0:u.pillR,56.0,saturate(e*5.0)),min(size.x,size.y));
      float d=box(p-c,size,r), over=mix(1.0,smoothstep(-2.0,2.0,d),smoothstep(0.0,0.06,g)), o=max(d,0.0), w=max(-d,0.0), out_=step(0.0,d);
      float3 tone=mark(p.x/u.W);
      float3 L=mix(tone,pearl,0.22)*exp(-abs(d)/2.6)*0.62;
      L+=tone*(exp(-o/22.0)*0.30+exp(-o/120.0)*0.14)*out_;
      L+=tone*(exp(-w/24.0)*0.24+exp(-w/90.0)*0.08)*(1.0-out_);
      return float4(L*live*fade,over); }

    // Wake: the dark dissolves in fine grains, in one smooth wave from the island. Dim colours with a little soft white; nothing sparkles.
    static float4 pixel(float2 p, constant U& u, float g){
      const float s=u.W/96.0; float2 id=floor(p/s), m=(id+0.5)*s;
      float far=length(float2(max(u.pillX,u.W-u.pillX),u.H)), h=hash(id.x*12.9+id.y*78.2);
      float at=0.81*length(m-float2(u.pillX,0.0))/far+0.07*h;                // mostly the wave, only a little chance
      float x=(g-at)/0.11, gone=smoothstep(0.0,1.0,x);                       // each grain fades, it doesn't blink
      float near=exp(-pow((x-0.25)/0.62,2.0))*smoothstep(0.0,0.10,g);
      float w=smoothstep(0.92,0.99,hash(id.x*4.7+id.y*31.1+9.0));             // about one grain in fifteen, in differing strength
      float3 L=mix(mark(m.x/u.W)*(0.20+0.16*h),pearl*0.46,w)*near*(1.0-gone*0.6)*(1.0-smoothstep(0.90,1.0,g));
      return float4(L,1.0-gone); }

    // Wake: the night lifts, with northern lights hanging from its edge.
    static float4 aurora(float2 p, constant U& u, float g){
      float H=u.H, x=p.x/u.W, live=smoothstep(0.0,0.12,g), fade=1.0-smoothstep(0.84,1.0,g);
      float hem=mix(H*1.17,-H*0.14,g)+H*(0.13*(n1(x*3.1+u.t*0.55)-0.5)+0.05*sin(x*9.0+u.t*2.2))*live;
      float a=hem-p.y, over=smoothstep(-H*0.02,H*0.16,a);                     // above the hem it is still night
      float fold=x*26.0+3.2*n1(x*5.0+u.t*0.7)+u.t*0.6;
      float ray=0.30+0.70*pow(n1(fold*1.7),1.6), fine=0.65+0.35*n1(fold*9.0-u.t*1.5);
      float up=saturate(a/(H*(0.30+0.26*n1(x*6.0+4.0+u.t*0.4)))), foot=smoothstep(-H*0.012,H*0.012,a);
      float3 tone=mix(float3(0.10,1.0,0.56),float3(0.10,0.62,0.95),smoothstep(0.10,0.50,up)); tone=mix(tone,float3(0.72,0.24,1.0),smoothstep(0.36,0.80,up));
      float3 L=tone*foot*pow(1.0-up,1.05)*ray*fine*1.15;
      L+=mix(tone,pearl,0.45)*exp(-abs(a)/(H*0.006))*ray*0.75*u.peak;
      L+=float3(0.10,0.80,0.55)*exp(-max(-a,0.0)/(H*0.10))*(1.0-foot)*0.16*ray;
      float2 cell=floor(p/42.0), f=fract(p/42.0)-0.5; float h=hash(cell.x*13.7+cell.y*71.3);
      if(h>0.70){ float2 j=float2(hash(h*91.0),hash(h*47.0))*0.7-0.35; float r=length((f-j)*42.0); L+=pearl*over*exp(-r*r/(0.4+h))*(h-0.6)*1.8; }
      return float4(L*live*fade,over*(1.0-smoothstep(0.92,1.0,g))); }

    // Pairing, kept to the top of the screen: Bluetooth arcs go out, light slams in from the edges, two sound beats come out.
    static float3 pairing(float2 p, float2 q, constant U& u){
      const float3 light=float3(0.25,0.64,1.0), blue=float3(0.0,0.51,0.99), deep=float3(0.0,0.32,0.92), tip=float3(0.62,0.82,1.0);
      float t=u.t, s=BARE?sqrt(q.x*q.x+900.0)-30.0:max(abs(q.x)-u.pillW*0.5,0.0), side=BARE?1.0:smoothstep(u.pillW*0.5-4.0,u.pillW*0.5+14.0,abs(q.x));
      float d=p.y; const float met=0.95;
      float3 L=float3(0);
      // 1. Bluetooth signal: quick arcs under the notch
      float2 a=q-float2(0.0,u.pillH*0.5-10.0), w=a*float2(0.62,1.30); float rad=length(w);     // flattened: wide and shallow
      float cone=smoothstep(-0.05,0.40,a.y/max(length(a),1.0));
      for(int i=0;i<3;i++){
        float age=t-i*0.11; if(age<0.0||age>0.50) continue;
        float k=1.0-age/0.50, R=46.0+78.0*(1.0-k*k), x=abs(rad-R);
        L+=mix(light,deep,1.0-k)*(exp(-x*x/7.0)*1.2+0.45*exp(-x/11.0))*cone*k*1.5; }
      // 2. linking: light rushes in from the screen's edges, faster and faster
      float reach=max(u.pillX-u.pillW*0.5,1.0);
      float g=saturate((t-0.40)/(met-0.40)), head=reach*(1.0-pow(g,2.4)); if(BARE) head-=30.0*smoothstep(0.8,1.0,g);
      float lit=smoothstep(-8.0,26.0,s-head)*step(0.40,t), out=1.0-smoothstep(1.50,2.05,t);
      float behind=max(s-head,0.0), hot=exp(-behind/90.0)*(1.0-smoothstep(met,met+0.12,t));
      float3 c=mix(light,deep,saturate(s/reach));
      L+=(c*(exp(-d/(2.4+4.0*hot))*1.3+0.60*exp(-d/(13.0+12.0*hot))+0.22*exp(-d/46.0)*hot)+tip*hot*exp(-d/2.0)*1.2*u.peak)
         *lit*(0.45+0.55*exp(-behind/340.0))*out*side;
      float x=min(p.x,u.W-p.x), enter=smoothstep(0.40,0.48,t)*(1.0-smoothstep(0.62,1.0,t));
      L+=blue*(exp(-x/3.0)*1.3+0.6*exp(-x/16.0))*exp(-d/110.0)*enter;
      // 3. impact: a flash and a shock that races back along the edge
      float since=t-met;
      if(since>0.0){
        float shock=since*1900.0, dx=(s-shock)/55.0;
        L+=tip*exp(-dx*dx)*(exp(-d/5.0)*1.4+0.5*exp(-d/24.0))*exp(-since*4.0)*u.peak*side;
        L+=mix(tip,blue,saturate(s/120.0))*exp(-s/150.0)*exp(-d/34.0)*exp(-since*9.0)*1.3;
        // ...and two beats of sound, the edge itself jumping
        for(int i=0;i<2;i++){
          float age=since-0.03-i*0.34; if(age<0.0) continue;
          float kick=smoothstep(0.0,0.045,age)*exp(-age*5.5)*(i==0?1.0:0.7);
          float wave=pow(0.5+0.5*sin(s*0.072-age*24.0),3.0)*(0.60+0.40*sin(s*0.029+age*11.0+float(i)*2.0));
          if(BARE) wave*=mix(0.3,1.0,smoothstep(0.0,150.0,s));              // the tallest two would stand like posts round the middle
          float env=exp(-s/300.0)*(BARE?1.0:smoothstep(0.0,34.0,s))*side*smoothstep(age*1500.0+40.0,age*1500.0-60.0,s);
          float thick=3.0+64.0*max(wave,0.0)*kick;
          L+=mix(light,blue,saturate(s/300.0))*(exp(-d*d/(thick*thick))*1.0+exp(-d/thick)*0.45)*env*min(kick*2.2,1.0); } }
      return L*smoothstep(238.0,165.0,d); }                       // gone by the end of the strip it is drawn in

    // Network. Packets run both ways along the bottom edge, with a port's two link lights in the corners.
    static float3 network(float2 p, constant U& u){
      const float3 green=float3(0.16,1.0,0.42), lime=float3(0.72,1.0,0.80), amber2=float3(1.0,0.70,0.10);
      float t=u.t, b=u.H-p.y, x=p.x;
      // the light starts at the cable's side and crosses over; from the middle if the side is not known
      bool mid=u.side>1.5, right=u.side>0.5&&!mid;
      float from=mid?u.W*0.5:(right?u.W:0.0), span=mid?u.W*0.5:u.W, dx=abs(x-from);
      float edge=smoothstep(130.0,60.0,b);
      bool in_=u.usb>0;
      float out=in_ ? 1.0-smoothstep(1.35,1.85,t) : 1.0-smoothstep(0.45,0.90,t);
      float g=saturate(t/(in_?0.65:0.60)), reach=in_ ? span*(g*g*(3.0-2.0*g)) : span+240.0;
      float lit=smoothstep(reach+24.0,reach-24.0,dx);
      if(!in_){                                                               // pulled out: the whole line is dragged off after the plug
        float k=saturate((t-0.12)/0.66), end=(span+240.0)*(1.0-pow(k,2.2));
        lit=smoothstep(end,end-240.0,mid?span-dx:dx);                         // a long soft tail
        out=1.0-smoothstep(0.80,0.92,t); }
      float linked=in_ ? smoothstep(1.0,1.08,t) : 1.0;                       // traffic settles into a solid link
      float3 L=float3(0);
      for(int lane=0;lane<2;lane++){                                          // one lane each way
        float dir=lane==0?1.0:-1.0, y=lane==0?2.0:12.0;
        float cell=(x-dir*t*1500.0)/46.0+float(lane)*7.3, id=floor(cell), f=fract(cell);
        float on=step(0.45,hash(id*3.7+float(lane)*19.0));
        float packet=on*smoothstep(0.0,0.10,f)*smoothstep(0.80,0.45,f);
        float d=abs(b-y);
        L+=mix(green,lime,packet*0.5)*(exp(-d*d/7.0)*1.2+0.35*exp(-d/9.0))*packet*(1.0-linked); }
      L+=green*(exp(-b/2.2)*(0.45+1.1*linked)+exp(-b/16.0)*(0.20+0.55*linked*exp(-max(t-1.08,0.0)*5.0)));
      L*=lit*out;
      // the two lamps beside a network socket, and the cable's own side lit a little way up
      float blink=step(0.35,fract(t*9.0+hash(floor(t*9.0))*0.6));
      float lamps=smoothstep(0.0,0.05,t)*out;
      // pulled out: they give a little inward, then shoot off the screen with the plug, trailing light behind them
      float pull=0.0, trail=1.0, away=1.0;
      if(!in_){
        float k=saturate((t-0.14)/0.40);
        pull=10.0*smoothstep(0.0,0.14,t)-120.0*k*k;
        trail=1.0+0.8*smoothstep(0.0,0.6,k);
        lamps=0.9; away=1.0-smoothstep(0.75,1.0,k); }
      float2 l=mid?float2(x,b):float2(dx,b-14.0), r=mid?float2(u.W-x,b):float2(dx,b-74.0);
      l.x-=pull; r.x-=pull;
      if(l.x>0.0) l.x/=trail;                                                 // the tail points back into the screen
      if(r.x>0.0) r.x/=trail;
      L+=green*exp(-length(l)/(mid?34.0:26.0))*1.5*lamps*away;
      L+=amber2*exp(-length(r)/(mid?34.0:26.0))*1.5*lamps*away*(linked>0.5?1.0:blink);
      if(!mid) L+=green*(exp(-dx/2.2)+0.35*exp(-dx/14.0))*exp(-b/110.0)*lamps*edge*(in_?1.0:1.0-smoothstep(0.10,0.40,t));
      return L*(mid?edge:smoothstep(215.0,140.0,b)); }

    // Cable. Light makes contact at the bottom edge, data rises into the Mac, then the line fills to the corners.
    static float3 cable(float2 p, constant U& u){
      bool sound=u.stick>2.5, store=u.stick>0.5&&!sound;
      if(u.stick>1.5&&!sound) return network(p,u);
      float3 base=store?float3(1.0,0.52,0.10):float3(0.05,0.82,0.78), far=store?float3(0.95,0.24,0.06):float3(0.0,0.45,0.85);
      if(sound){ base=float3(1.0,0.22,0.62); far=float3(0.52,0.24,1.0); }
      float3 tip=mix(base,pearl,0.55);
      float t=u.t, b=u.H-p.y;
      // dx counts from the cable's side, or from the middle if the side is not known
      bool mid=u.side>1.5;
      float span=mid?u.W*0.5:u.W, dx=mid?abs(p.x-u.W*0.5):(u.side>0.5?u.W-p.x:p.x);
      float edge=smoothstep(215.0,120.0,b);
      float3 c=mix(base,far,saturate(dx/span));
      float3 L=float3(0);
      if(sound&&u.usb>0){
        // a string of light runs out from the plug, still shaking, and sounds two beats before it rests
        float hit=exp(-t*7.0)*smoothstep(0.0,0.04,t);
        L+=tip*exp(-dx*dx/(90.0*90.0))*(exp(-b/5.0)*2.0+0.8*exp(-b/34.0))*hit*1.9*u.peak;
        float g=saturate(t/0.75), reach=(span+60.0)*(1.0-pow(1.0-g,2.0)), lit=smoothstep(reach+8.0,reach-60.0,dx);
        float beat=0.0; for(int i=0;i<2;i++){ float a=t-0.72-i*0.34; if(a>0.0) beat+=smoothstep(0.0,0.09,a)*exp(-a*6.0); }
        float amp=14.0*exp(-t*2.0)+26.0*beat, out=1.0-smoothstep(1.40,1.85,t);
        float wave=sin(dx*0.021-t*17.0)*0.62+sin(dx*0.047-t*29.0)*0.38;
        float y=1.0+amp*(0.5+0.5*wave)*(0.35+0.65*exp(-dx/(span*0.7))), d=abs(b-y);
        L+=mix(c,tip,0.12*beat)*exp(-d*d/(9.0+16.0*beat))*1.5*lit*out*(1.0+0.15*beat)*mix(1.0,u.peak,beat);
        L+=c*(0.60*exp(-d/(8.0+7.0*beat))+0.16*smoothstep(y+2.0,y-6.0,b)+0.30*beat*exp(-b/20.0))*lit*out*(1.0+0.3*beat);
        float hx=(dx-reach)/16.0; L+=tip*exp(-hx*hx)*exp(-d/5.0)*(1.0-smoothstep(0.60,0.75,t)); }
      else if(u.usb>0){
        // contact
        float hit=exp(-t*7.0)*smoothstep(0.0,0.04,t);
        L+=tip*exp(-dx*dx/(110.0*110.0))*(exp(-b/4.0)*1.6+0.6*exp(-b/34.0))*(hit*1.6)*u.peak;
        float g0=saturate(t/1.05), front=span*(g0*g0*(3.0-2.0*g0));
        if(store){
          // data: blocks stream in from the plug, piled high there and thinning out ahead, then sink into the line.
          float cell=15.0, rows=5.5;
          float pile=rows*(0.16+0.84*exp(-dx/(span*0.30)))*smoothstep(0.02,0.22,t)*(1.0-smoothstep(0.82,1.10,t));
          float row=floor(b/cell), fy=fract(b/cell);
          float cx=(dx-t*(560.0-38.0*row))/cell+row*5.3, id=floor(cx), fx=fract(cx);     // each row at its own pace
          float r1=hash(id*1.37+row*17.1), r2=hash(id*2.11+row*7.7+3.0);
          float on=step(0.30+0.09*row,r1)*saturate(pile-row);
          float sq=smoothstep(0.08,0.20,fx)*smoothstep(0.92,0.80,fx)*smoothstep(0.08,0.20,fy)*smoothstep(0.92,0.80,fy);
          float halo_=exp(-length(float2(fx-0.5,fy-0.5))*3.2);
          float ahead=smoothstep(front+10.0,front-30.0,dx), hot=step(0.80,r2);          // some blocks burn brighter
          L+=mix(c,tip,0.25+0.6*hot)*(sq*(0.55+0.75*hot)+0.16*halo_)*on*ahead*1.25; }
        else {
          // a device: a circuit wakes up. Tracks leave the edge, run level and drop back, with a pad at each bend.
          const float3 track[6]={float3(-0.10,0.36,42.0),float3(-0.10,0.27,27.0),float3(-0.10,0.17,13.0),float3(0.41,0.63,30.0),float3(0.45,0.58,14.0),float3(0.68,0.90,20.0)};
          float live=1.0-smoothstep(1.02,1.40,t);
          for(int i=0;i<6;i++){
            float s0=track[i].x*span, e0=track[i].y*span, h=track[i].z;
            float y=min(h,min(dx-s0,e0-dx));
            float d=abs(b-max(y,0.0))*(y<h?0.707:1.0), in_=smoothstep(-6.0,2.0,y);
            float run=smoothstep(front+6.0,front-6.0,dx), behind=max(front-dx,0.0);
            float pulse=exp(-behind/90.0)+0.8*pow(0.5+0.5*sin(dx*0.030-t*24.0+float(i)*2.0),10.0);
            L+=mix(c,tip,saturate(pulse)*0.7)*(exp(-d*d/2.2)*1.1+0.30*exp(-d/6.0))*(0.55+1.1*pulse)*run*in_*live;
            for(int n=0;n<2;n++){
              float nx=n==0?s0+h:e0-h; if(nx<0.0) continue;
              float since=(front-nx)/span; if(since<0.0) continue;
              float r=length(float2(dx-nx,b-h)), flash=exp(-since*9.0);
              L+=mix(c,tip,0.4+0.6*flash)*(smoothstep(5.2,4.0,r)*(0.9+1.4*flash)+(0.25+1.0*flash)*exp(-r/(6.0+9.0*flash)))*live; } } }
        // the line: grows away from the cable, then surges when the transfer is done
        float g=saturate(t/1.05), reach=span*(g*g*(3.0-2.0*g));
        float lit=smoothstep(reach+30.0,reach-30.0,dx);
        float surge=smoothstep(0.98,1.12,t)*exp(-max(t-1.08,0.0)*5.0), out=1.0-smoothstep(1.25,1.85,t);
        float flow=0.75+0.5*pow(0.5+0.5*sin(dx*0.045-t*22.0),3.0);          // ripples running in from the cable
        L+=c*(exp(-b/(2.2+1.2*surge))*1.2+0.45*exp(-b/(12.0+9.0*surge)))*lit*flow*(0.80+0.25*surge)*out;
        float hx=(dx-reach)/18.0; L+=tip*exp(-hx*hx)*exp(-b/4.0)*(1.0-smoothstep(0.95,1.05,t)); }
      else {
        // pulled out: the whole line is dragged off after the plug, as with the network
        float k=saturate((t-0.12)/0.66), end=(span+240.0)*(1.0-pow(k,2.2)), ox=mid?span-dx:dx;
        L+=mix(base,far,saturate(ox/span))*(exp(-b/2.2)*1.5+0.55*exp(-b/16.0))*smoothstep(end,end-240.0,ox)*(1.0-smoothstep(0.80,0.92,t));
        // a small light at the plug leaves first
        float m=saturate((t-0.14)/0.40), x=ox-(10.0*smoothstep(0.0,0.14,t)-120.0*m*m); if(x>0.0) x/=1.0+0.8*m;
        L+=tip*exp(-length(float2(x,b-10.0))/26.0)*1.2*(1.0-smoothstep(0.75,1.0,m)); }
      return L*edge; }

    // Way round the edge from the middle of the bottom: right is positive, and the middle of the top is W+H either way.
    static float lap(float2 p, constant U& u){
      float a=u.W*0.5-abs(p.x-u.W*0.5), s=u.W*0.5+u.H-p.y+a*mix(-1.0,1.0,smoothstep(0.7,0.3,p.y/u.H));
      return p.x<u.W*0.5?-s:s; }

    // Another screen: light runs round this one to where they touch, crosses, and runs on round the other in the next colours.
    static float3 screens(float2 p, constant U& u){
      const float t=u.t; float2 at=float2(u.seamX,u.seamY); float S=u.W+u.H;
      float d=max(-box(p-float2(u.W,u.H)*0.5,float2(u.W,u.H)*0.5,12.0),0.0);
      float off=abs(lap(p,u)-lap(at,u)); off=min(off,2.0*S-off);                         // 0 where they touch, S on the far side
      float k,back,c,vis,env;
      if(u.power<6.5){ k=saturate(t/0.85); back=off-S*(1.0-k*k*(3.0-2.0*k)); c=0.5*(1.0-off/S);
        vis=smoothstep(0.0,0.12,t)*(1.0-smoothstep(0.90,1.55,t)); env=smoothstep(0.55,0.88,t)*(1.0-smoothstep(1.0,1.6,t)); }
      else if(u.power<7.5){ k=saturate((t-0.80)/0.95); back=(S+60.0)*k*k*(3.0-2.0*k)-off; c=0.5+0.5*off/S;
        vis=smoothstep(0.78,0.90,t)*(1.0-smoothstep(1.70,2.35,t)); env=smoothstep(0.70,0.95,t)*(1.0-smoothstep(1.1,1.8,t)); }
      else { k=saturate(t/0.95); back=(S+60.0)*k*(2.0-k)-off; c=0.5*(1.0-off/S);
        vis=1.0-smoothstep(0.55,1.2,t); env=smoothstep(0.0,0.08,t)*(1.0-smoothstep(0.10,0.60,t)); }
      float on=smoothstep(-50.0,30.0,back), tail=exp(-max(back,0.0)/420.0); float3 tone=mark(c);
      float3 L=tone*(exp(-d/2.6)*(0.25+0.55*tail)+exp(-d/15.0)*(0.08+0.30*tail)+exp(-d/38.0)*0.13*tail)*on*vis;
      bool upright=u.seamX<1.0||u.seamX>u.W-1.0;
      float2 q=upright?float2(p.y-u.seamY,p.x-u.seamX):float2(p.x-u.seamX,p.y-u.seamY);
      float r=length(float2(max(abs(q.x)-u.seamL+20.0,0.0),q.y));
      L+=mark(0.5)*(exp(-r/3.0)*0.50+exp(-r/20.0)*0.36+exp(-r/44.0)*0.18)*env;
      return L*smoothstep(108.0,55.0,d); }

    // A timer's end: where its line ran out, two soft waves leave the island and run down both sides, warm at first and then its own blue.
    static float3 timeUp(float2 p, float2 q, constant U& u){
      const float3 warm=float3(1.0,0.62,0.34), cool=float3(0.42,0.60,1.0);
      const float t=u.t; float S=u.W+u.H, off=S-abs(lap(p,u));                             // 0 at the island, S at the middle of the bottom
      float d=max(-box(p-float2(u.W,u.H)*0.5,float2(u.W,u.H)*0.5,12.0),0.0);
      float3 tone=mix(warm,cool,smoothstep(0.02,0.55,off/S));
      float on=0.0, lead=0.0;
      for(int i=0;i<2;i++){ float k=saturate((t-0.55*float(i))/1.25), back=(S+300.0)*k*(2.0-k)-off, in_=smoothstep(-70.0,50.0,back)*step(0.001,k);
        on=max(on,in_); lead+=in_*exp(-max(back,0.0)/300.0)*(i==0?1.0:0.8); }
      float3 L=tone*(exp(-d/2.6)*(0.30+0.50*lead)+exp(-d/15.0)*(0.10+0.28*lead)+exp(-d/38.0)*0.12*lead)*on;
      float e=BARE?length(float2(q.x*0.18,q.y)):box(q,float2(u.pillW,u.pillH)*0.5,u.pillR), r=max(e,0.0), beat=0.0;                // and nothing inside it, for a screen without a notch
      for(int i=0;i<2;i++){ float a=t-0.55*float(i); beat+=smoothstep(0.0,0.14,a)*(1.0-smoothstep(0.14,1.0,a)); }
      L+=warm*(exp(-r/12.0)*0.45+exp(-r/34.0)*0.22)*exp(min(e,0.0)/4.0)*beat;
      return L*smoothstep(108.0,55.0,d)*(1.0-smoothstep(1.55,2.6,t)); }

    // A break: wide and slow. It wells up from the middle of the bottom, comes half way up the sides, and breathes out.
    static float3 rest(float2 p, constant U& u){
      const float t=u.t; float s=abs(lap(p,u)), reach=u.W*0.5+u.H*0.55, k=saturate(t/1.5);
      float d=max(-box(p-float2(u.W,u.H)*0.5,float2(u.W,u.H)*0.5,12.0),0.0);
      float on=smoothstep(-320.0,40.0,(reach+340.0)*k*(2.0-k)-s)*(1.0-smoothstep(reach-260.0,reach,s));
      float breath=smoothstep(0.0,0.5,t)*(0.80-0.20*cos((t-0.2)*4.4))*(1.0-smoothstep(1.9,2.9,t));
      float3 tone=mix(float3(0.16,0.88,0.46),float3(0.14,0.78,0.72),saturate(s/reach));
      return tone*(exp(-d/3.0)*0.42+exp(-d/18.0)*0.34+exp(-d/44.0)*0.20)*on*breath*smoothstep(108.0,55.0,d); }

    // Work: thin and quick. Two bright ends run from the middle of the bottom up to the island, as the line is whole again, and it lights once.
    static float3 work(float2 p, float2 q, constant U& u){
      const float t=u.t; const float3 blue=float3(0.36,0.54,1.0);
      float S=u.W+u.H, k=saturate(t/1.05), back=(S+60.0)*k*k*(3.0-2.0*k)-abs(lap(p,u));
      float d=max(-box(p-float2(u.W,u.H)*0.5,float2(u.W,u.H)*0.5,12.0),0.0);
      float on=smoothstep(-26.0,16.0,back), wide=smoothstep(-120.0,80.0,back), lead=exp(-max(back,0.0)/170.0)*(1.0-smoothstep(1.0,1.3,t));       // the glow's end is softer than the line's, or it looks cut
      float3 L=mix(blue,pearl,0.35*lead)*(exp(-d/2.2)*(0.44+0.46*lead)*on+(exp(-d/12.0)*(0.09+0.34*lead)+exp(-d/34.0)*0.13*lead)*wide)*smoothstep(0.0,0.1,t);
      float e=BARE?length(float2(q.x*0.18,q.y)):box(q,float2(u.pillW,u.pillH)*0.5,u.pillR), r=max(e,0.0);
      L+=blue*(exp(-r/10.0)*0.60+exp(-r/32.0)*0.28)*exp(min(e,0.0)/4.0)*smoothstep(0.85,1.05,t)*(1.0-smoothstep(1.05,1.9,t));
      return L*smoothstep(108.0,55.0,d)*(1.0-smoothstep(1.5,2.2,t)); }
    // A job's end. Done: its line, whole along the bottom, swells and runs on up both sides to the island. Failed: the line comes
    // from the left, stops short, and falls into red pieces. That one is red whatever colours the card has.
    static float3 job(float2 p, float2 q, constant U& u){
      const float t=u.t; float S=u.W+u.H, b=u.H-p.y;
      if(u.power>12.5){
        const float3 red=float3(1.0,0.16,0.12), pale=float3(1.0,0.62,0.52);
        float k=saturate(t/0.50), stop=u.W*0.62, head=stop*k*(2.0-k), hit=smoothstep(0.44,0.52,t), gone=exp(-max(t-0.50,0.0)/0.30);
        float came=smoothstep(head+6.0,head-30.0,p.x)*(1.0-hit);                                    // still in one piece
        float far=abs(p.x-stop), over=smoothstep(far-60.0,far+60.0,(t-0.50)*u.W*1.4)*hit;            // the break runs out from where it stopped
        float e=abs(fract((p.x-u.W*0.5)/26.0+0.5)-0.5)*26.0, gap=mix(13.5,8.0,smoothstep(0.50,1.0,t)), piece=smoothstep(gap+1.5,gap-1.5,e);
        float beat=0.72+0.28*cos((t-0.62)*6.2832/0.9);
        float3 L=mix(red,pale,0.35)*(exp(-b/2.6)*0.95+exp(-b/16.0)*0.34+exp(-b/40.0)*0.12)*came;
        L+=red*(exp(-b/2.6)*1.15*piece+exp(-b/16.0)*0.52*mix(1.0,piece,0.35)+exp(-b/42.0)*0.26)*over*beat;
        float r=length(float2(p.x-stop,b)); L+=pale*(exp(-r/7.0)*0.9+exp(-r/30.0)*0.5)*hit*gone;
        return L*smoothstep(108.0,55.0,b)*smoothstep(0.0,0.08,t)*(1.0-smoothstep(1.45,2.2,t)); }
      const float3 leaf=float3(0.24,0.88,0.62), blue=float3(0.30,0.78,1.0);
      float way=abs(lap(p,u)), d=max(-box(p-float2(u.W,u.H)*0.5,float2(u.W,u.H)*0.5,12.0),0.0);       // 0 at the middle of the bottom, S at the island
      float k=saturate((t-0.18)/1.15), back=mix(u.W*0.5+40.0,S+300.0,k*(2.0-k))-way;
      float on=smoothstep(-60.0,40.0,back), lead=exp(-max(back,0.0)/300.0)*on*smoothstep(0.18,0.32,t);
      float swell=smoothstep(0.0,0.24,t)*(1.0-smoothstep(0.30,1.05,t))*smoothstep(u.W*0.5+60.0,u.W*0.5-60.0,way);
      float3 tone=mix(leaf,blue,smoothstep(0.45,1.0,way/S));
      float3 L=tone*(exp(-d/2.6)*(0.36+0.50*lead+0.45*swell)+exp(-d/15.0)*(0.12+0.30*lead+0.30*swell)+exp(-d/38.0)*(0.13*lead+0.12*swell))*on;
      float e=BARE?length(float2(q.x*0.18,q.y)):box(q,float2(u.pillW,u.pillH)*0.5,u.pillR), r=max(e,0.0);
      L+=blue*(exp(-r/12.0)*0.50+exp(-r/34.0)*0.24)*exp(min(e,0.0)/4.0)*smoothstep(0.92,1.12,t)*(1.0-smoothstep(1.15,2.0,t));   // it lands
      return L*smoothstep(108.0,55.0,d)*smoothstep(0.0,0.08,t)*(1.0-smoothstep(1.40,2.3,t)); }

    // Full by MagSafe: the lamp on the plug turns from amber to green, the magnet lets out two soft rings, and green runs round both ways.
    static float3 magsafe(float2 p, constant U& u){
      const float t=u.t; const float3 green=float3(0.12,0.86,0.40), orange=float3(1.0,0.50,0.10);
      float2 at=float2(0.0,u.H);                       // the port is next to the hinge, so the very corner
      float a=u.W*0.5-abs(p.x-u.W*0.5), b=u.H-p.y, d=max(-box(p-float2(u.W,u.H)*0.5,float2(u.W,u.H)*0.5,12.0),0.0);
      float s=u.W*0.5+b+a*mix(-1.0,1.0,smoothstep(0.7,0.3,p.y/u.H)), whole=u.W+u.H;    // way round the edge from the middle of the bottom
      float way=abs((p.x<u.W*0.5?-s:s)+u.W*0.5+u.H-at.y); way=min(way,2.0*whole-way);     // and from the plug, the shorter way
      float turn=smoothstep(0.45,0.80,t); float3 lamp=mix(orange,green,turn);
      float r=length(p-at);                             // everything here is round, about the corner
      float3 L=(mix(lamp,pearl,0.25)*exp(-pow(r/13.0,2.0))*0.95+lamp*(exp(-r/22.0)*0.50+exp(-r/50.0)*0.24))*smoothstep(0.0,0.25,t);
      for(int i=0;i<2;i++){ float k=saturate((t-0.62-0.22*float(i))/0.85); float x=r-155.0*(1.0-pow(1.0-k,2.0));
        L+=green*(exp(-x*x/10.0)*0.50+exp(-abs(x)/12.0)*0.12)*sin(3.1416*k)*(1.0-0.35*float(i)); }
      float k=saturate((t-0.75)/1.15), back=(whole+60.0)*k*k*(3.0-2.0*k)-way, on=smoothstep(-60.0,40.0,back)*smoothstep(0.75,0.85,t);
      float lead=exp(-max(back,0.0)/260.0)*on*(1.0-smoothstep(1.7,2.0,t));
      L+=mix(green,float3(0.34,0.96,0.55),lead)*(exp(-d/2.4)*(0.42+0.40*lead)+exp(-d/14.0)*(0.16+0.24*lead)+exp(-d/36.0)*0.10*(0.5+lead))*on*smoothstep(108.0,55.0,d);
      return L*(1.0-smoothstep(2.05,2.75,t)); }

    // Full by USB-C: ten cells fill along the bottom from the cable's side, then close up into one green line.
    static float3 cells(float2 p, constant U& u){
      const float t=u.t; const float3 green=float3(0.12,0.86,0.40);
      bool both=u.side>1.5; float x=both?min(p.x,u.W-p.x):u.side>0.5?u.W-p.x:p.x, b=u.H-p.y;
      float n=both?5.0:10.0, w=u.W/10.0, id=clamp(floor(x/w),0.0,n-1.0);
      float at=0.10+1.05*id/n, lit=smoothstep(at-0.08,at+0.14,t), fresh=lit*(1.0-smoothstep(at+0.15,at+0.65,t));   // when this cell fills
      float whole=smoothstep(1.35,1.70,t), swell=whole*(1.0-smoothstep(1.70,2.15,t));
      float gap=mix(7.0,-6.0,whole), e=abs(x-(id+0.5)*w)-(w*0.5-gap);                          // past the end of the cell when positive
      float fill=smoothstep(3.0,-3.0,e), near=smoothstep(26.0,-26.0,e);
      float3 tone=mix(green,float3(0.40,0.98,0.60),max(fresh,swell*0.6));
      float3 L=tone*(exp(-pow(max(b-3.0,0.0)/2.2,2.0))*fill*(0.62+0.28*fresh+0.15*swell)+(exp(-b/15.0)*(0.20+0.30*fresh+0.20*swell)+exp(-b/46.0)*(0.07+0.12*fresh+0.12*swell))*mix(near,1.0,whole))*lit;
      L+=green*exp(-pow(max(b-3.0,0.0)/2.2,2.0))*fill*0.10*smoothstep(0.0,0.15,t)*(1.0-lit);   // cells still empty
      return L*(1.0-smoothstep(1.95,2.6,t)); }

    // Battery. Low: a line along the bottom drains to what is left, then breathes. Full: green climbs both sides to the island.
    static float3 battery(float2 p, constant U& u){
      const float t=u.t; float a=u.W*0.5-abs(p.x-u.W*0.5), b=u.H-p.y;
      if(u.power<2.5){
        bool worse=u.power>1.5, two=u.stick>0.5;                                  // two: a mouse or a keyboard, a short line on each side
        float3 tone=worse?float3(1.0,0.13,0.10):two?float3(1.0,0.64,0.08):float3(1.0,0.46,0.10);
        float whole=u.W*(two?0.19:0.5), k=smoothstep(0.30,1.15,t), half_=whole*mix(1.0,u.tail,k), e=u.W*0.5-a; if(two) e=abs(e-u.W*0.24);
        float in_=1.0-smoothstep(half_-14.0,half_+10.0,e), beat=worse?0.75:1.35;
        float breath=t>1.15?0.72+0.28*cos((t-1.15)*6.2832/beat):1.0;
        float fade=smoothstep(0.0,0.30,t)*(1.0-smoothstep(worse?2.35:2.05,worse?2.85:2.6,t));
        float r=length(float2(max(e-half_+8.0,0.0),b));                           // round the ends, so the glow has no sides
        float3 L=(mix(tone,pearl,0.22)*exp(-b/2.4)*0.95*in_+tone*(exp(-r/15.0)*0.42+exp(-r/42.0)*0.20))*breath;
        L+=tone*exp(-abs(e-half_)/26.0)*exp(-b/10.0)*0.45*k*(1.0-k)*4.0;       // the ends glow as they draw in
        L+=tone*exp(-b/2.0)*0.13*smoothstep(0.30,0.6,t)*(two?1.0-smoothstep(whole-14.0,whole+10.0,e):1.0);                          // the empty part stays faintly marked
        return L*fade; }
      float d=max(-box(p-float2(u.W,u.H)*0.5,float2(u.W,u.H)*0.5,12.0),0.0);
      float s=u.W*0.5+b+a*mix(-1.0,1.0,smoothstep(0.7,0.3,p.y/u.H));             // way round the edge from the middle of the bottom
      float whole=u.W+u.H+(BARE?40.0:-u.pillW*0.5), k=saturate(t/1.35), head=whole*k*k*(3.0-2.0*k), back=head-s;
      float on=smoothstep(-60.0,40.0,back), lead=exp(-max(back,0.0)/260.0)*on*(1.0-smoothstep(1.15,1.5,t));
      float3 tone=mix(float3(0.10,0.78,0.36),float3(0.30,0.95,0.52),lead);
      float3 L=tone*(exp(-d/2.4)*(0.42+0.40*lead)+exp(-d/14.0)*(0.16+0.24*lead)+exp(-d/36.0)*0.10*(0.5+lead))*on;
      return L*smoothstep(0.0,0.15,t)*(1.0-smoothstep(1.55,2.25,t))*smoothstep(108.0,55.0,d); }

    // Without a notch: the light lands on the top edge, and the edge takes it in. It gets wider and lower as it goes.
    static float3 landing(float2 p, constant U& u){
      float dx=p.x-u.pillX, x=abs(dx), y=p.y, size=min(u.W/1512.0,1.0), w=mix(120.0,330.0,u.hit)*size,   // smaller on the little screens in the settings
         low=smoothstep(108.0,55.0,y), sink=mix(1.0,0.55,u.hit);
      float3 tone=mix(mix(mint,float3(0.20,0.72,1.0),saturate(y/34.0+0.4*x/w)),amber,saturate(u.warm));
      if(u.pair>0) tone=mix(float3(0.25,0.64,1.0),float3(0.0,0.40,0.95),saturate(y/40.0+0.4*x/w));
      float wide=exp(-x*x/(w*w)), core=exp(-x*x/(w*w*0.45));
      float3 L=(u.pair>0?0.85:1.0)*(0.85*exp(-y/2.4)*core*mix(tone,pearl,u.pair>0?0.1:0.45)+(0.58*exp(-y/(14.0*sink))+0.26*exp(-y/(38.0*sink)))*wide*tone*(0.75+0.5*n1(dx*0.022+u.t*3.0+40.0)))*u.halo;
      if(u.hitA>0&&u.pair==0){                                                // what the splash throws off runs away along the edge
        float R=330.0*size*u.hit; float3 f=exp(-pow((x-R+float3(-9.0,0.0,9.0))/46.0,2.0));
        L+=(exp(-y/1.8)*0.85*f+exp(-y/9.0)*0.30*tone*f.g)*u.hitA;
        float d=length(float2(dx*0.55,y)), c=(atan2(dx*0.55,y+6.0)+3.2)*7.0, id=floor(c), h=hash(id*5.1); float2 dr=float2((fract(c)-0.5)*(d+6.0)/7.0,d-8.0-88.0*u.hit*(0.15+0.85*hash(id*2.3)));
        L+=mix(tone,pearl,0.6)*exp(-dot(dr,dr)/3.0)*step(0.35,h)*1.4*u.hitA; }
      return L*low; }

    fragment float4 lightFragment(V in [[stage_in]], constant U& u [[buffer(0)]]) {
      float2 p=in.p.xy/u.scale+float2(u.ox,u.oy), q=p-float2(u.pillX,u.pillY+u.pillH*0.5);
      float3 L=float3(0); float dark=0;
      if(u.wakeOn>0){ float4 w=u.style<0.5?silk(q,u,u.wake):u.style<1.5?ripple(q,u,u.wake):u.style<2.5?sunrise(p,u,u.wake):u.style<3.5?neon(p,u,u.wake):u.style<4.5?pixel(p,u,u.wake):aurora(p,u,u.wake); L=w.rgb; dark=w.a; }
      else if(u.usb!=0){ L=cable(p,u); }
      else if(u.power>0){ L=u.power>11.5?job(p,q,u):u.power>10.5?work(p,q,u):u.power>9.5?rest(p,u):u.power>8.5?timeUp(p,q,u):u.power>5.5?screens(p,u):u.power>4.5?cells(p,u):u.power>3.5?magsafe(p,u):battery(p,u); }
      else if(u.pair>0){ L=pairing(p,q,u); }
      else {
        float2 e=p; if(u.side>1.5) e.x=min(p.x,u.W-p.x); else if(u.side>0.5) e.x=u.W-p.x;
        // Glow has to be gone by the inner edge of the strips it's drawn in.
        float2 ds=rail(e,u.H); float edge=smoothstep(108.0,55.0,ds.x);
        if(u.plugA>0){ float b=u.plug-ds.y; L+=(current(ds,b,u.tail,u.t,u.peak,false)+specks(ds,b+max(u.t-0.5,0.0)*900.0,620,40,1.0)*mix(mint,pearl,0.5)*1.3)*u.plugA*edge; }
        if(u.unplugA>0){ float b=ds.y-u.unplug; L+=current(ds,b,u.tail,u.t,1.0,true)*u.unplugA*0.9*edge; }
        if(u.unplug>0&&u.warm>0){ float b=ds.y-u.unplug; b+=max(u.t-0.5,0.0)*2200.0; float s=specks(ds,b,2300,-60,7.0); L+=s*1.7*mix(amber,float3(1.0,0.25,0.10),saturate(b/1500.0))*u.warm*edge; }
      }
      if(BARE){ if(u.halo>0||u.hitA>0) L+=landing(p,u); }
      else if(u.halo>0||u.hitA>0){
        float d=max(box(q,float2(u.pillW,u.pillH)*0.5,u.pillR),0.0), low=smoothstep(108.0,55.0,p.y), an=atan2(q.x,q.y+u.pillH);
        float3 tone=mix(mix(mint,float3(0.20,0.72,1.0),saturate(d/34.0)),amber,saturate(u.warm));
        if(u.pair>0) tone=mix(float3(0.25,0.64,1.0),float3(0.0,0.40,0.95),saturate(d/40.0));
        float soft=u.pair>0?0.85:1.0; L+=soft*(0.85*exp(-d/2.4)*mix(tone,pearl,u.pair>0?0.1:0.45)+(0.42*exp(-d/13.0)+0.14*exp(-d/36.0))*tone*(0.75+0.5*n1(an*4.0+u.t*3.0)))*u.halo*low;
        if(u.hitA>0&&u.pair==0){ float R=66.0*u.hit, k=u.hitA*low; float3 dd=abs(d-R+float3(-0.6,0.0,0.6));
          L+=(exp(-dd/1.8)*0.85+exp(-dd/9.0)*0.30*tone+exp(-abs(d-R*0.55)/3.0)*0.35*tone)*k;
          float c=(an+3.2)*7.0, id=floor(c), h=hash(id*5.1); float2 dr=float2((fract(c)-0.5)*(d+30.0)/7.0,d-R*(0.7+0.75*h));
          L+=mix(tone,pearl,0.6)*exp(-dot(dr,dr)/3.0)*step(0.35,h)*1.4*k; } }
      L=min(max((u.power>12.5?L:dye(L,p,u))*u.gain*u.level,0.0),u.peak);
      // A little noise hides banding in the soft glow.
      float n=(hash(dot(in.p.xy,float2(12.9898,78.233)))-0.5)/255.0; float m=max(L.r,max(L.g,L.b)); if(m>0.004) L=max(L+n,0.0);
      return float4(L,max(dark,saturate(m*0.8))); }
    """
}

// MARK: - Timing

/// How the desktop comes back on wake or unlock.
enum WakeStyle: String, CaseIterable {
    case silk, ripple, sunrise, neon, pixel, aurora      // in the shader's order
    var name: String { rawValue.capitalized }
    var index: Float { Float(Self.allCases.firstIndex(of: self)!) }
}

enum CableKind: Int { case device, storage, network, audio }

/// What each reaction looks like at a moment in time. No state, so tests can
/// step through it.
enum LightScore {
    enum Reaction: Equatable {
        case plugIn, unplug, wake(WakeStyle), glow(warm: Bool), pair, usb(kind: CableKind, out: Bool), battery(BatteryNews), gadget, charged(magSafe: Bool), screen(Crossing), timeUp, rest, work, job(done: Bool), custom(Plugin, out: Bool)
        enum Crossing: Int { case leave, arrive, back }
        var isWake: Bool {
            switch self {
            case .wake: true
            case .custom(let p, _): p.manifest.kind == .wake
            default: false
            }
        }
        /// What Reduce Motion gets instead: a soft glow round the island, warm when something leaves or runs low.
        var still: Reaction {
            switch self {
            case .glow: self
            case .unplug, .usb(_, out: true), .battery(.low), .battery(.critical), .gadget, .screen(.back), .timeUp, .rest, .job(done: false), .custom(_, out: true): .glow(warm: true)
            default: .glow(warm: false)
            }
        }
    }

    /// Whether what a card is about comes in by a port.
    static func hasCable(_ id: String) -> Bool { !["pairLight", BatteryNews.low.key, BatteryNews.critical.key, Gadgets.key, Displays.key, Effect.timer.id, Effect.rest.id, Effect.work.id, Effect.progress.id].contains(id) }

    /// How fast it plays. Added effects have been checked for flashes up to a speed, and never go faster, in a preview either.
    static func pace(_ r: Reaction, _ speed: Double) -> Double {
        let all = P.speed * speed
        if case .custom = r { return min(all, Inspector.fastest) }
        return all
    }

    /// When the light reaches the island and the battery should appear.
    static let arrival = 0.5

    static func duration(_ r: Reaction) -> Double {
        switch r {
        case .plugIn: 1.45
        case .unplug: 0.9
        case .wake(.silk): 1.25
        case .wake(.ripple): 0.95
        case .wake(.sunrise): 1.35
        case .wake(.neon): 1.30
        case .wake(.pixel): 1.55
        case .wake(.aurora): 1.60
        case .glow: 0.9
        case .pair: 2.1
        case .usb(_, let out): out ? 0.95 : 1.9
        case .charged(let magSafe): magSafe ? 2.75 : 2.6
        case .timeUp: 2.7
        case .rest: 2.9
        case .work: 2.2
        case .job(let done): done ? 2.4 : 2.3
        case .screen(let c): [.leave: 1.65, .arrive: 2.4][c] ?? 1.25
        case .custom(let p, let out): p.duration(out: out)
        case .battery(let n): [.low: 2.6, .critical: 2.85][n] ?? 2.25
        case .gadget: 2.6
        }
    }

    /// How far the light travels: up the side, round the corner, to the island.
    static func railLength(_ u: LightUniforms) -> Float {
        let toIsland = u.side == ChargerSide.right.rawValue ? u.W - u.pillX : u.pillX
        return u.H - 26 + 1.5708 * 26 + max(0, toIsland - u.pillW / 2 - 26)
    }

    static let stripDepth: CGFloat = 112

    /// The parts of the screen an effect draws in, from the top left, in points.
    static func strips(for r: Reaction, size: CGSize, side: Float) -> [CGRect] {
        let d = stripDepth, w = size.width, h = size.height
        func bottom(_ tall: CGFloat) -> CGRect { CGRect(x: 0, y: h - tall, width: w, height: tall) }
        let top = CGRect(x: 0, y: 0, width: w, height: d)
        func sides(_ tall: CGFloat) -> [CGRect] { [CGRect(x: 0, y: d, width: d, height: tall), CGRect(x: w - d, y: d, width: d, height: tall)] }
        switch r {
        case .wake: return [CGRect(origin: .zero, size: size)]
        // No taller than the light is, with some room to spare; see --reach.
        case .usb(.device, out: true), .usb(.storage, out: true), .usb(.audio, out: true): return [bottom(d)]
        case .usb, .battery(.low), .battery(.critical), .gadget, .charged(magSafe: false): return [bottom(192)]
        case .custom(let p, _): return p.strips(size)
        case .pair: return [CGRect(x: 0, y: 0, width: w, height: 240)]
        case .glow: return [top]
        case .plugIn, .unplug:
            let both = sides(h - d)
            return [top] + (side != ChargerSide.right.rawValue ? [both[0]] : []) + (side != ChargerSide.left.rawValue ? [both[1]] : [])
        case .job(done: false): return [bottom(d)]
        case .battery(.full), .screen, .timeUp, .rest, .work, .job: return [top, bottom(d)] + sides(h - 2 * d)
        case .charged(magSafe: true): return [top, bottom(220)] + sides(h - d - 220)       // room for the rings in the corner
        }
    }

    static func ramp(_ a: Double, _ b: Double, _ x: Double) -> Float {
        let k = min(max((x - a) / (b - a), 0), 1); return Float(k * k * (3 - 2 * k))
    }

    /// Evens the effects out, so that at one setting they all give about as much light. Measured with `--timings`.
    static func level(_ r: Reaction) -> Float {
        switch r {
        case .wake(.aurora): 0.72
        case .plugIn: 1.45
        case .unplug: 1.5
        case .pair: 0.80
        case .usb(.network, out: true): 0.68
        case .screen(.arrive): 1.25
        case .charged(magSafe: true): 1.15
        case .work: 1.4
        case .custom(let p, _): p.level
        default: 1
        }
    }

    static func apply(_ r: Reaction, at t: Double, to u: inout LightUniforms) {
        u.t = Float(t); u.level = level(r)
        if u.notch == 0 {
            // Nothing to go round: it all starts and ends at a point on the edge. An effect of someone else's still gets a place and a size.
            if case .custom = r {} else { u.pillY = 0; u.pillW = 0; u.pillH = 0; u.pillR = 0 }
            if r == .plugIn { u.level *= 1.2 }                      // as much light as is seen round a notch
        }
        switch r {
        case .plugIn:
            // Gathers speed, as if the island is pulling it in, then the tail follows it through.
            u.plug = railLength(u) * Float(pow(min(t / arrival, 1), 1.5))
            u.tail = 420 - 360 * ramp(arrival - 0.05, arrival + 0.3, t)
            u.plugA = ramp(0, 0.06, t) * (1 - ramp(arrival + 0.05, arrival + 0.4, t))
            let k = min(max((t - arrival) / 0.6, 0), 1)
            u.hit = Float(1 - pow(1 - k, 2.6))
            u.hitA = t < arrival ? 0 : Float(pow(1 - k, 1.6))
            u.halo = ramp(arrival - 0.04, arrival + 0.08, t) * (1 - ramp(0.85, 1.42, t))
        case .unplug:
            let k = min(t / 0.5, 1)
            u.unplug = railLength(u) * Float(1 - pow(k, 1.7) * 0.99)
            u.tail = 190
            u.unplugA = ramp(0, 0.04, t) * (1 - ramp(0.4, 0.6, t))
            u.warm = 1 - ramp(0.45, 0.88, t)
            u.halo = 0.7 * (1 - ramp(0, 0.28, t))
        case .wake(let style):
            u.wakeOn = 1; u.style = style.index
            // How long the whole reveal takes. Some are clear of the screen before the end of it.
            let whole = [.ripple: 0.95, .neon: 1.40, .pixel: 1.50][style] ?? duration(r) - 0.2, k = min(t / whole, 1)
            switch style {
            case .silk: u.wake = Float(1 - pow(1 - k, 2.3))
            case .ripple: u.wake = Float(0.35 * k + 0.65 * k * k * (3 - 2 * k))
            case .sunrise: u.wake = Float(1 - pow(1 - pow(k, 1.25), 1.9))
            case .neon, .pixel: u.wake = Float(k)
            case .aurora: u.wake = Float(0.4 * k + 0.6 * k * k * (3 - 2 * k))
            }
            // The island catches the last of the silk, throws the ripple, meets the sun.
            let peak = [.ripple, .neon, .pixel].contains(style) ? 0.06 : duration(r) - 0.36
            u.halo = ramp(peak - 0.05, peak + 0.08, t) * (1 - ramp(peak + 0.08, peak + 0.34, t)) * 0.9
            if style == .neon || style == .pixel { u.halo = 0 }      // these two stay calm
            u.hit = ramp(peak, peak + 0.34, t)                      // without a notch, how far it has spread along the edge
        case .pair:
            u.pair = 1
            let met = 0.95                                  // the two beams reach the notch
            let k = min(max((t - met) / 0.7, 0), 1)
            u.hit = Float(1 - pow(1 - k, 2.6))
            u.hitA = t < met ? 0 : Float(pow(1 - k, 1.6))
            u.halo = max(ramp(0, 0.05, t) * (1 - ramp(0.25, 0.55, t)) * 0.8, ramp(met - 0.03, met + 0.03, t) * (1 - ramp(met + 0.1, 2.0, t)) * 1.6)
        case .usb(let kind, let out):
            u.usb = out ? -1 : 1; u.stick = Float(kind.rawValue)
        case .charged(let magSafe): u.power = magSafe ? 4 : 5
        case .custom(let p, let out): u.leaving = out ? 1 : 0; u.length = Float(p.duration(out: out))
        case .screen(let c): u.power = Float(6 + c.rawValue)
        case .timeUp: u.power = 9
        case .rest: u.power = 10
        case .work: u.power = 11
        case .job(let done): u.power = done ? 12 : 13
        case .battery(let n):
            u.power = Float(n.rawValue + 1); u.tail = Float(n == .critical ? P.levels.critical : P.levels.low) / 100
            if n == .full { u.halo = ramp(1.2, 1.45, t) * (1 - ramp(1.55, 2.2, t)) * 0.6; u.hit = ramp(1.3, 2.2, t) }
        case .gadget: u.power = 1; u.stick = 1; u.tail = Float(GadgetRules.low) / 100
        case .glow(let warm):
            u.warm = warm ? 1 : 0
            u.halo = ramp(0, 0.3, t) * (1 - ramp(0.4, 0.88, t)) * 0.8
            u.hit = ramp(0.2, 0.88, t)
        }
    }
}

// MARK: - Window

private final class LightPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class LivingLight: NSObject {
    static let shared = LivingLight()
    /// Draws power reactions above the lock screen. It has its own window, so the
    /// black cover that `shared` keeps up under the lock screen is left alone.
    static let lock = LivingLight()
    /// Draws on another screen, in step with `shared`.
    static let far = LivingLight()
    /// Copies of what `shared` plays, one for each further screen. They are made when it starts and go when it ends.
    private(set) static var beside: [LivingLight] = []

    private var space: LockSpace?
    private var waiting: DispatchWorkItem?
    private var guarding: Timer?
    /// The screen was off: draw on black, then turn it off again.
    private(set) var dim = false
    private var dimmedAt = Date.distantPast
    private var litAt = Date.distantPast

    private var renderer: LightRenderer?
    private var preparing = false
    private var panel: LightPanel?
    private var screen: NSScreen?                              // the one the panel is on
    private var strips: [CAMetalLayer] = []
    private var link: CADisplayLink?
    /// When it began. Lights that play together share one, so that they stay in step whatever each screen's refresh rate.
    final class Start { var at: CFTimeInterval? }
    private var start = Start()
    private var reaction: LightScore.Reaction?
    private var base = LightUniforms()
    private(set) var coveredAt: Date?
    /// Frames drawn in the last reaction, for tests and debug snapshots.
    private(set) var frames = 0
    private var run = 0
    private var pace = 1.0, noHalo = false
    private var values: [Float] = [0], slowFrames = 0          // a plugin's controls, and how often it held things up
    private var cableShown: (kind: CableKind, out: Bool)?
    private var languageShown = false                          // the next language takes its place
    private var onArrival: (@MainActor () -> Void)?
    private var awake: NSObjectProtocol?

    static var gentle: Bool { Motion.reduceMotion }

    /// Compiles the shader off the main thread so the first reaction is instant.
    func prepare() {
        guard renderer == nil, !preparing else { return }
        preparing = true
        DispatchQueue.global(qos: .utility).async {
            let r = LightRenderer()
            DispatchQueue.main.async { MainActor.assumeIsolated { LivingLight.shared.renderer = r; LivingLight.shared.preparing = false } }
        }
    }

    // MARK: reactions

    /// Shows the charger going in or out. `showBattery` runs as the light
    /// reaches the island, or right away when there's no light to wait for.
    func powerChanged(plugged: Bool, showBattery: @escaping @MainActor () -> Void) {
        let already = Self.lock.dim          // the charger moved again while the last light was on black
        Self.lock.cancelWait()
        if plugged { remember("livingLightPower") }
        if !plugged, !P.outLight { Self.lock.finish(); showBattery(); return }
        if let c = IslandController.shared {
            let locked = LockCards.isLocked
            // macOS may light the screen for the charger before it tells anyone about it.
            guard c.lightScreen != nil else { Self.lock.finish(); finish(); showBattery(); return }
            let asleep = c.displayAsleep
            let dark = already || (P.livingLightDark && (asleep || Self.lock.litByCharger))
            if locked || dark || asleep {
                if P.livingLightLocked, Busy.shared.answer(.passing) == .play, dark || !asleep, !dark || !Self.lidClosed { Self.lock.playLocked(plugged: plugged, wake: dark) }
                else { Self.lock.finish() }                      // never leave the black up
                if !locked { showBattery() }
                return
            }
        }
        guard P.livingLightPower, !Screens.quiet(), coveredAt == nil else { showBattery(); return }
        if reaction?.isWake == true {                      // let the desktop come back first
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                MainActor.assumeIsolated { if SystemModel.shared.plugged == plugged { self.powerChanged(plugged: plugged, showBattery: showBattery) } }
            }
            return
        }
        if show("livingLightPower", plugged ? .plugIn : .unplug, out: !plugged), plugged { onArrival = showBattery } else { showBattery() }
    }

    // MARK: over the lock screen

    private func cancelWait() { waiting?.cancel(); waiting = nil }

    /// Lights the screen if it's off, waits until it can be seen, then plays.
    private func playLocked(plugged: Bool, wake: Bool) {
        renderer = renderer ?? Self.shared.renderer
        guard renderer != nil else { Self.shared.prepare(); return }
        if wake {
            // Black goes up while the screen is still off, so nothing else is seen when it lights.
            guard let screen = IslandController.shared?.lightScreen, blackout(on: screen) else { finish(); return }
            var id = IOPMAssertionID(0)
            IOPMAssertionDeclareUserActivity("Glow charging light" as CFString, kIOPMUserActiveLocal, &id)
        }
        // A display that was off needs a moment to fade up before anything on it is seen.
        whenVisible(tries: 40, settle: wake ? 0.45 : 0) {
            let light = LivingLight.lock
            guard SystemModel.shared.plugged == plugged,
                  light.show("livingLightPower", plugged ? .plugIn : .unplug, out: !plugged) else { light.complete(); return }
        }
    }

    /// Runs `then` once the display is on and nothing else is being drawn; gives up after four seconds.
    private func whenVisible(tries: Int, settle: Double, _ then: @escaping @MainActor () -> Void) {
        guard tries > 0, let c = IslandController.shared else { finish(); return }
        let ready = !c.displayAsleep && (dim || LockCards.isLocked || Self.shared.isIdle)
        if ready && settle == 0 { waiting = nil; then(); return }
        let work = DispatchWorkItem {
            MainActor.assumeIsolated { LivingLight.lock.whenVisible(tries: tries - 1, settle: ready ? 0 : settle, then) }
        }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (ready ? settle : 0.1), execute: work)
    }

    func screenLit() { litAt = Date() }

    /// Docks and adapters drop out in sleep and come back after it, which isn't someone plugging them in.
    func justWoke(_ seconds: Double) -> Bool { litAt.isWithin(seconds) }

    /// The screen came on a moment ago and nobody touched the Mac.
    private var litByCharger: Bool { litAt.isWithin(1.5) && !Self.touched(since: litAt.addingTimeInterval(-1)) }

    static func touched(since: Date) -> Bool {
        let kinds: [CGEventType] = [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .scrollWheel, .keyDown, .flagsChanged]
        let idle = kinds.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? .infinity
        return idle < Date().timeIntervalSince(since)
    }

    /// Covers the screen in black, above the lock screen when there is one.
    func blackout(on screen: NSScreen) -> Bool {
        finish()
        let p = makePanel(on: screen)
        p.backgroundColor = .black
        p.level = .screenSaver
        dim = true; dimmedAt = Date()
        if LockCards.isLocked { return raise(p) }
        p.orderFrontRegardless()
        return true
    }

    /// The reaction has run its course.
    private func complete() { if dim { darken() } else { finish() } }

    /// Turns the screen off again, keeping it black until it is. If someone has
    /// started using the Mac meanwhile, the black comes away and the screen stays on.
    private func darken() {
        stopDrawing()
        guard !Self.touched(since: dimmedAt) else { finish(); return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset"); p.arguments = ["displaysleepnow"]
        guard (try? p.run()) != nil else { finish(); return }
        awaitDark(tries: 20)
    }

    private func awaitDark(tries: Int) {
        guard dim else { return }
        guard tries > 0, let c = IslandController.shared, !Self.touched(since: dimmedAt),
              !c.displayAsleep else { finish(); return }
        let work = DispatchWorkItem { MainActor.assumeIsolated { LivingLight.lock.awaitDark(tries: tries - 1) } }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: work)
    }

    private static var lidClosed: Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool ?? false
    }

    /// Moves the window above the lock screen. False if this macOS doesn't allow it.
    func raise(_ p: NSPanel) -> Bool {
        if space == nil { space = LockSpace() }
        guard let space else { return false }
        space.show(p)
        p.orderFrontRegardless()
        return space.holds(p)
    }

    /// A wireless device just linked. Stays quiet if anything else is on screen.
    func connected() {
        guard P.livingLight, P.bool("pairLight", true), !Screens.quiet(), coveredAt == nil, isIdle else { return }
        show("pairLight", .pair)
    }

    /// Where the charger is. Kept, because once it is out no port can say it was there.
    private static var chargerSide: Float = 2
    static func noteChargerSide() {
        guard let screen = IslandController.shared?.lightScreen else { return }
        let id = IslandController.displayID(screen)
        if CGDisplayIsBuiltin(id) != 0, case .usbC(let side)? = ChargePort.current() { chargerSide = side }
        else { chargerSide = ChargerSide.current(on: id).rawValue }
    }

    /// The side the light for a card comes from.
    private func side(for id: String, out: Bool) -> Float {
        switch id {                                        // the lookups are slow, and once it's out no port can be asked
        case "livingLightPower": if !out { Self.noteChargerSide() }; return Self.chargerSide
        case Effect.key(.network): if !out { cableSide = USB.networkSide() }; return cableSide
        case Effect.key(.device), Effect.key(.storage), Effect.key(.audio): return usbSide
        case BatteryNews.full.key: return chargeSide
        default: return 2
        }
    }

    /// While Glow is quiet nothing asks for the side, but pulling the cable out later has to come from the right one.
    private func remember(_ id: String) { if Busy.shared.answer(.passing) != .play { _ = side(for: id, out: false) } }

    /// Plays what a card has been set to. `own` is its own effect; `tones` go before the colours it has.
    @discardableResult
    func show(_ id: String, _ own: LightScore.Reaction, out: Bool = false, seam: Seam? = nil, side known: Float? = nil, tones: [Tone]? = nil) -> Bool {
        var s = Shown.of(id, own, out: out)
        if let tones { s.look.colours = tones }
        var from = known ?? side(for: id, out: out)
        if id == Displays.key { from = seam.map { s in s.x <= 0 ? 0 : s.x >= (IslandController.shared?.lightScreen?.frame.width ?? 0) ? 1 : 2 } ?? 1 }
        let start = Start()
        func play(_ light: LivingLight, on screen: NSScreen?) -> Bool {
            let away = screen.map { !Screens.isOwn($0) } ?? false, from = screen.map { Screens.side(from, on: $0) } ?? from
            // Without a cable, a card's own effect has always been drawn for side 0.
            return light.play(away && s.reaction == own ? own.withoutPorts : s.reaction, look: s.look, side: s.reaction == own && !LightScore.hasCable(id) ? 0 : from, from: from, on: screen, seam: seam, start: start)
        }
        // The lock screen, and a display that comes or goes, are about the Mac's own screen whatever has been chosen.
        let screens = self === Self.shared && id != Displays.key ? Screens.now() : []
        guard play(self, on: screens.first) else { return false }
        for screen in screens.dropFirst() {
            let light = LivingLight()
            light.renderer = renderer
            if play(light, on: screen) { Self.beside.append(light) }
        }
        return note(id, true)
    }

    /// Where the network cable is; kept so that pulling it out plays from the same side.
    var cableSide: Float = 2
    /// Where the last USB device was; the tests in the menu use it too.
    private var usbSide: Float = 0

    /// A cable went in or out. A charger or wake effect already on screen wins.
    func cable(_ kind: CableKind, out: Bool, side: Float? = nil) {
        var replacing = false                          // a network adapter is also a USB device; the network wins
        if let (current, leaving) = cableShown {
            // A hub brings several devices at once: don't start over for each, only for something more telling.
            replacing = leaving == out ? kind.rawValue > current.rawValue : current != .network || kind == .network
        }
        if !out { remember(Effect.key(kind)) }
        guard P.livingLight, P.bool(Effect.key(kind), true), !out || P.outLight, !Self.lock.justWoke(4), !Screens.quiet(), coveredAt == nil, isIdle || replacing else { return }
        if let side { usbSide = side }
        if show(Effect.key(kind), .usb(kind: kind, out: out), out: out), !Self.gentle { cableShown = (kind, out) }
    }

    /// On, and some seconds after waking up.
    var isReady: Bool { P.livingLight && !Self.lock.justWoke(4) && coveredAt == nil }

    /// Whether a rule may play now, leaving aside what is on screen.
    func hears(_ who: Quiet.Asker, own: Bool = false) -> Bool { isReady && !Screens.quiet(for: who, own: own) }
    /// The same for anything that isn't a rule.
    var hearsRules: Bool { hears(.passing) }

    /// Something a rule was waiting for. False while another effect is on; a device's own rule replaces what other cables show.
    func play(_ r: Rule, side: Float, tones: [Tone]? = nil) -> Bool {
        let language = r.when.kind == .language
        guard isIdle || (r.when.kind == .device && cableShown != nil) || (language && languageShown), show(r.key, r.effect.into, side: side, tones: tones) else { return false }
        languageShown = language
        return true
    }
    /// The keyboard has gone on to a language without a light.
    func endLanguage() { if languageShown { finish() } }

    /// Where the USB-C charger is.
    private var chargeSide: Float = 0

    /// The battery is low or full. False if it can't be seen now and is worth another try.
    func battery(_ n: BatteryNews) -> Bool {
        // In the quiet hours it counts as shown, even on a locked Mac, or it would come in the morning.
        let may = Busy.shared.answer(n == .full ? .lasting : .warning)
        guard P.livingLight, P.bool(n.key, true), may != .drop else { return true }
        guard may == .play, !Screens.hidden, coveredAt == nil, isIdle else { return false }
        guard n == .full, let port = ChargePort.current() else { return show(n.key, .battery(n)) }
        if case .usbC(let side) = port { chargeSide = side }
        return show(n.key, .charged(magSafe: port == .magSafe))
    }

    /// Puts the veil up while nobody can see the desktop.
    func cover() {
        Self.far.finish()
        guard P.livingLightWake, !Self.gentle, coveredAt == nil, renderer != nil,
              let screen = IslandController.shared?.lightScreen else { return }
        finish()
        makePanel(on: screen).backgroundColor = .black
        panel?.orderFrontRegardless()
        coveredAt = Date()
    }

    /// Lifts it. Safe to call at any time.
    func uncover() {
        guard coveredAt != nil else { return }
        coveredAt = nil
        guard P.livingLightWake, !Self.gentle, playWake(nextWake()) else { finish(); return }
    }

    /// Looks after the veil for as long as it is up and the screen is lit. Stops by itself.
    func watchCover() {
        guarding?.invalidate()
        guarding = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { timer in
            MainActor.assumeIsolated {
                let light = LivingLight.shared
                guard light.coveredAt != nil, IslandController.shared?.displayAsleep == false else { timer.invalidate(); return }
                light.failsafe()
            }
        }
        guarding?.tolerance = 0.2
    }

    /// A screen came, went or changed size. Nothing may stay behind on the wrong one.
    func screensChanged() {
        guard let panel else { return }
        if coveredAt != nil {
            if let screen = IslandController.shared?.lightScreen { panel.setFrame(screen.frame, display: true) } else { finish() }
        } else if let screen, !Screens.connected.contains(where: { IslandController.displayID($0) == IslandController.displayID(screen) && $0.frame == panel.frame }) {
            leave()                                         // the other screens play on
        }
    }

    /// The veil must never outlive the lock screen, even if macOS skips a notification.
    func failsafe() {
        guard let since = coveredAt, Date().timeIntervalSince(since) > 1, !LockCards.isLocked else { return }
        // Lifting it before the screen lights up would play in the dark.
        if IslandController.shared?.displayAsleep != false { return }
        uncover()
    }

    /// The chosen wake animation, or the next one round when they take turns.
    private func nextWake() -> String {
        let all = WakeStyle.allCases.map(\.rawValue) + Plugins.shared.wakes.map(\.key)
        if all.contains(P.wakeStyle) { return P.wakeStyle }
        if P.wakeStyle != "rotate" { return WakeStyle.silk.rawValue }      // a plugin that is gone
        let turn = P.defaults.integer(forKey: "wakeTurn")
        P.defaults.set((turn + 1) % all.count, forKey: "wakeTurn")
        return all[abs(turn) % all.count]
    }

    private func playWake(_ id: String) -> Bool {
        let r: LightScore.Reaction = Plugins.shared.plugin(id).map { .custom($0, out: false) } ?? .wake(WakeStyle(rawValue: id) ?? .silk)
        return note(id, play(r, look: Looks.shared[id].painted(id, r), from: 2))
    }

    /// The card that played last, for anyone who wonders what that light was.
    private(set) static var last: (id: String, at: Date)?
    /// What it was about, when the card alone doesn't say: "Magic Mouse, 12%".
    static var about: String?
    private func note(_ id: String, _ played: Bool) -> Bool {
        if played { Self.last = (id, Date()); Self.about = nil }
        return played
    }

    /// Dims the screen first, so it looks as it will on wake.
    func previewWake(_ id: String) {
        guard renderer != nil else { prepare(); return }
        if Self.gentle { play(.glow(warm: false)); return }
        guard coveredAt == nil, let screen = IslandController.shared?.lightScreen else { return }
        finish()
        let p = makePanel(on: screen)
        p.backgroundColor = .black; p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.25; p.animator().alphaValue = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            MainActor.assumeIsolated {
                let light = LivingLight.shared
                guard light.panel === p, light.coveredAt == nil else { return }
                p.alphaValue = 1
                if !light.playWake(id) { light.finish() }
            }
        }
    }

    // MARK: drawing

    func playBeside(_ r: LightScore.Reaction, look: Look, on screen: NSScreen, seam: Seam) {
        guard !Self.gentle else { return }                 // the glow is for the island only
        renderer = renderer ?? Self.shared.renderer
        play(r, look: look, on: screen, seam: seam)
    }

    @discardableResult
    func play(_ asked: LightScore.Reaction, look: Look = Look(), side: Float = 0, from: Float? = nil, on other: NSScreen? = nil, seam: Seam? = nil, start: Start = Start()) -> Bool {
        guard let renderer else { Self.shared.prepare(); return false }
        guard let c = IslandController.shared, let screen = other ?? c.lightScreen else { finish(); return false }
        let r = Self.gentle ? asked.still : asked
        if self === Self.shared { for light in [Self.far] + Self.beside { light.finish() } }      // half an effect on the other screen makes no sense
        let size = screen.frame.size
        let reuse = r.isWake || dim ? panel : nil          // keep the cover up until the first frame is ready
        if reuse == nil { finish() } else { stopDrawing() }
        let p = reuse ?? makePanel(on: screen)
        p.setFrame(screen.frame, display: false)
        guard let root = p.contentView?.layer else { finish(); return false }

        // An idle menu bar app gets napped by macOS, which could hold back the first frames.
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Living light")
        let pill = c.pill(on: screen)
        base = LightUniforms()
        base.W = Float(size.width); base.H = Float(size.height)
        base.side = side; base.from = from ?? side
        if !Self.gentle { look.apply(to: &base) }
        if case .custom(let p, _) = r { values = p.values(look) } else { values = [0] }
        let touch = seam ?? (side == 1 ? .left(of: size) : .right(of: size))      // with no other screen, away from the cable
        base.seamX = Float(touch.x); base.seamY = Float(touch.y); base.seamL = Float(touch.half)
        base.pillX = Float(pill.midX - screen.frame.minX); base.pillY = Float(screen.frame.maxY - pill.maxY)
        base.pillW = Float(pill.width); base.pillH = Float(pill.height); base.pillR = Float(min(IslandModel.shared.cornerRadius, pill.height / 2))
        base.notch = IslandController.hasNotch(screen) ? 1 : 0
        base.peak = Float(pow(min(max(screen.maximumPotentialExtendedDynamicRangeColorComponentValue, 1), 3), 1 / 2.2))

        let rects = LightScore.strips(for: r, size: size, side: base.side)
        let scale = r.isWake ? 1 : screen.backingScaleFactor
        CATransaction.begin(); CATransaction.setDisableActions(true)
        strips = rects.map { rect in
            let l = CAMetalLayer()
            l.device = renderer.device
            l.pixelFormat = LightRenderer.format
            l.colorspace = CGColorSpace(name: CGColorSpace.extendedDisplayP3)
            l.wantsExtendedDynamicRangeContent = base.peak > 1
            l.isOpaque = false
            l.framebufferOnly = true
            l.maximumDrawableCount = 2                        // a third takes up to 16 MB more and saves no frame; see --cost
            l.contentsScale = scale
            l.frame = CGRect(x: rect.minX, y: size.height - rect.maxY, width: rect.width, height: rect.height)
            l.drawableSize = CGSize(width: (rect.width * scale).rounded(), height: (rect.height * scale).rounded())
            root.addSublayer(l)
            return l
        }
        CATransaction.commit()

        reaction = r; self.start = start; frames = 0; slowFrames = 0
        pace = LightScore.pace(r, Self.gentle ? 1 : look.speed)
        noHalo = r.isWake && c.fullscreenForLight
        if self === Self.lock, LockCards.isLocked {
            guard raise(p) else { finish(); return false }
        } else {
            #if TOOLS
            if Screens.pretend == nil { p.orderFrontRegardless() }          // nothing to put it on
            #else
            p.orderFrontRegardless()
            #endif
        }
        // The screen's own link keeps going for a window that isn't on an ordinary desktop.
        let dl = screen.displayLink(target: self, selector: #selector(tick(_:)))
        dl.add(to: .main, forMode: .common)
        link = dl
        // If the display never asks for frames, don't leave anything on screen.
        run += 1
        let mine = run
        DispatchQueue.main.asyncAfter(deadline: .now() + LightScore.duration(r) / pace + 1) {
            MainActor.assumeIsolated { if self.run == mine, self.reaction != nil { self.complete() } }
        }
        return true
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let r = reaction, let renderer else { finish(); return }
        let now = link.targetTimestamp
        let begin = start.at ?? now
        start.at = begin
        let t = max(now - begin, 0) * pace
        guard t < LightScore.duration(r) else { complete(); return }
        if t >= LightScore.arrival, let arrived = onArrival { onArrival = nil; arrived() }
        // Follow the island as it opens, so the glow keeps to its edge.
        if let pill = screen.flatMap({ IslandController.shared?.pill(on: $0) }) {
            base.pillW += (Float(pill.width) - base.pillW) * 0.2
            base.pillH += (Float(pill.height) - base.pillH) * 0.2
        }
        LightScore.apply(r, at: t, to: &base)
        if noHalo { base.halo = 0 }   // no island to light up
        guard let buffer = renderer.queue.makeCommandBuffer() else { return }
        for layer in strips {
            guard let drawable = layer.nextDrawable() else { continue }
            var u = base
            u.scale = Float(layer.contentsScale)
            u.ox = Float(layer.frame.minX); u.oy = base.H - Float(layer.frame.maxY)
            renderer.encode(u, r, values, into: drawable.texture, buffer)
            buffer.present(drawable)
        }
        if case .custom(let p, _) = r { guardAgainst(p, buffer) }
        buffer.commit()
        frames += 1
        // The plain cover can go once a drawn veil is on screen in its place.
        if frames == 3, r.isWake { panel?.backgroundColor = .clear }
    }

    /// A plugin that holds up the graphics card is taken down there and then.
    private func guardAgainst(_ p: Plugin, _ buffer: MTLCommandBuffer) {
        let mine = run
        buffer.addCompletedHandler { b in
            let failed = b.status == .error
            guard failed || b.gpuEndTime - b.gpuStartTime > 0.030 else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard self.run == mine, self.reaction != nil else { return }
                self.slowFrames += failed ? 5 : 1
                if self.slowFrames >= 5 {
                    // On every screen at once, so that it counts as one time.
                    (Self.beside.contains { $0 === self } ? Self.shared : self).complete()
                    Plugins.shared.heldUp(p)
                }
            } }
        }
    }

    private func makePanel(on screen: NSScreen) -> LightPanel {
        let p = LightPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar                                  // over the menu bar, just under the island
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        #if TOOLS
        if Tools.unseen { p.alphaValue = 0.01 }
        #endif
        if self === Self.lock { p.canBecomeVisibleWithoutLogin = true }
        p.isReleasedWhenClosed = false
        p.animationBehavior = .none
        p.setAccessibilityElement(false)
        p.contentView?.wantsLayer = true
        p.setFrame(screen.frame, display: false)
        panel = p; self.screen = screen
        return p
    }

    #if TOOLS
    /// Where it is drawing, and what the shader is told about that screen.
    var drawing: (frame: CGRect, told: LightUniforms, sharp: CGFloat, reaction: LightScore.Reaction)? {
        guard let panel, let reaction else { return nil }
        return (panel.frame, base, strips.first?.contentsScale ?? 0, reaction)
    }
    #endif

    private func stopDrawing() {
        link?.invalidate(); link = nil
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = nil
        // Cut short before the light arrived: still say what happened.
        if let arrived = onArrival { onArrival = nil; arrived() }
        strips.forEach { $0.removeFromSuperlayer() }; strips = []
        reaction = nil; cableShown = nil; languageShown = false
    }

    /// Takes everything down, on every screen. Nothing of this is left running.
    func finish() {
        if self === Self.shared { for light in Self.beside { light.leave() } }
        leave()
    }

    /// Takes down this window only.
    private func leave() {
        stopDrawing()
        cancelWait(); dim = false
        coveredAt = nil
        panel?.orderOut(nil); panel = nil; screen = nil
        space?.hide()
        Self.beside.removeAll { $0 === self }
    }

    var isIdle: Bool { panel == nil && link == nil && strips.isEmpty && (self !== Self.shared || Self.beside.isEmpty) }
}

extension Date {
    /// Less than that many seconds ago. Something from the future isn't recent: the clock has been set back since.
    func isWithin(_ seconds: Double, of now: Date = Date()) -> Bool { (0..<seconds).contains(now.timeIntervalSince(self)) }
}
