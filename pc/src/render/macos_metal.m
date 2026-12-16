#ifndef GL_SILENCE_DEPRECATION
#define GL_SILENCE_DEPRECATION
#endif
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <IOSurface/IOSurface.h>
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>
#import <OpenGL/CGLCurrent.h>
#import <OpenGL/CGLIOSurface.h>
#import <OpenGL/gl3.h>
#import <QuartzCore/CAMetalLayer.h>
#include <SDL3/SDL.h>
#include "macos_metal.h"

static id<MTLDevice> g_dev;
static id<MTLCommandQueue> g_queue;
static CAMetalLayer* g_layer;
static int g_perf_hud;
static id<MTLRenderPipelineState> g_comp_pipe;
static id<MTLFXSpatialScaler> g_scaler;
static int g_scaler_iw, g_scaler_ih, g_scaler_ow, g_scaler_oh, g_scaler_hdr;

typedef struct {
    IOSurfaceRef surf;
    id<MTLTexture> mtl_tex;
    GLuint gl_tex;
    GLuint gl_fbo;
    int w, h;
} SharedSurface;

static SharedSurface g_game_surf, g_ui_surf;
static id<MTLTexture> g_upscaled_tex;
static int g_upscaled_w, g_upscaled_h;

static const char* kMetalShaders =
    "#include <metal_stdlib>\n"
    "using namespace metal;\n"
    "struct VOut { float4 pos [[position]]; float2 uv; };\n"
    "vertex VOut vs_quad(uint vid [[vertex_id]]) {\n"
    "  VOut o;\n"
    "  float2 c = float2((vid & 1) != 0 ? 1.0 : 0.0, (vid & 2) != 0 ? 1.0 : 0.0);\n"
    "  o.uv = float2(c.x, 1.0 - c.y);\n"
    "  o.pos = float4(c * 2.0 - 1.0, 0.0, 1.0);\n"
    "  return o;\n"
    "}\n"
    "struct Uniforms { float4 rect; float hdr_on; float paper; float boost; float pad; };\n"
    "fragment float4 fs_compose(VOut in [[stage_in]],\n"
    "                           texture2d<float> gameTex [[texture(0)]],\n"
    "                           texture2d<float> uiTex [[texture(1)]],\n"
    "                           constant Uniforms& u [[buffer(0)]]) {\n"
    "  constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
    "  float2 g_uv = (in.uv - u.rect.xy) / max(u.rect.zw, float2(1e-5));\n"
    "  float3 game = float3(0.0);\n"
    "  if (g_uv.x >= 0.0 && g_uv.x <= 1.0 && g_uv.y >= 0.0 && g_uv.y <= 1.0) {\n"
    "    game = gameTex.sample(s, float2(g_uv.x, 1.0 - g_uv.y)).rgb;\n"
    "    if (u.hdr_on > 0.5) {\n"
    "      float3 lin = pow(clamp(game, 0.0, 1.0), 2.2);\n"
    "      float luma = dot(lin, float3(0.2126, 0.7152, 0.0722));\n"
    "      float hi = smoothstep(0.55, 1.0, luma);\n"
    "      game = lin * u.paper * (1.0 + hi * u.boost);\n"
    "    }\n"
    "  }\n"
    "  float4 ui = uiTex.sample(s, float2(in.uv.x, 1.0 - in.uv.y));\n"
    "  if (u.hdr_on > 0.5) {\n"
    "    ui.rgb = pow(clamp(ui.rgb, 0.0, 1.0), 2.2) * u.paper;\n"
    "  }\n"
    "  float3 outc = game * (1.0 - ui.a) + ui.rgb;\n"
    "  return float4(outc, 1.0);\n"
    "}\n";

static NSWindow* sdl_nswindow(SDL_Window* win)
{
    if (!win) return nil;
    return (__bridge NSWindow*)SDL_GetPointerProperty(SDL_GetWindowProperties(win),
                                                      SDL_PROP_WINDOW_COCOA_WINDOW_POINTER, NULL);
}

static bool ensure_metal(void)
{
    if (g_dev) return true;
    g_dev = MTLCreateSystemDefaultDevice();
    if (!g_dev) return false;
    g_queue = [g_dev newCommandQueue];
    NSError* err = nil;
    id<MTLLibrary> lib = [g_dev newLibraryWithSource:[NSString stringWithUTF8String:kMetalShaders]
                                             options:nil error:&err];
    if (!lib) return false;
    MTLRenderPipelineDescriptor* pd = [[MTLRenderPipelineDescriptor alloc] init];
    pd.vertexFunction = [lib newFunctionWithName:@"vs_quad"];
    pd.fragmentFunction = [lib newFunctionWithName:@"fs_compose"];
    pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA16Float;
    g_comp_pipe = [g_dev newRenderPipelineStateWithDescriptor:pd error:&err];
    return g_comp_pipe != nil;
}

static void release_shared(SharedSurface* s)
{
    if (s->gl_fbo) { glDeleteFramebuffers(1, &s->gl_fbo); s->gl_fbo = 0; }
    if (s->gl_tex) { glDeleteTextures(1, &s->gl_tex); s->gl_tex = 0; }
    s->mtl_tex = nil;
    if (s->surf) { CFRelease(s->surf); s->surf = NULL; }
    s->w = s->h = 0;
}

static unsigned int ensure_shared(SharedSurface* s, int w, int h)
{
    if (w <= 0 || h <= 0) return 0;
    if (!ensure_metal()) return 0;
    if (s->w == w && s->h == h && s->gl_fbo) return s->gl_fbo;
    release_shared(s);

    NSDictionary* props = @{
        (id)kIOSurfaceWidth: @(w),
        (id)kIOSurfaceHeight: @(h),
        (id)kIOSurfaceBytesPerElement: @(8),
        (id)kIOSurfacePixelFormat: @((uint32_t)'RGhA')
    };
    s->surf = IOSurfaceCreate((__bridge CFDictionaryRef)props);
    if (!s->surf) return 0;

    MTLTextureDescriptor* td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA16Float
                                                                                  width:(NSUInteger)w
                                                                                 height:(NSUInteger)h
                                                                              mipmapped:NO];
    td.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    td.storageMode = MTLStorageModeManaged;
    s->mtl_tex = [g_dev newTextureWithDescriptor:td iosurface:s->surf plane:0];

    CGLContextObj cgl = CGLGetCurrentContext();
    if (!cgl || !s->mtl_tex) { release_shared(s); return 0; }

    glGenTextures(1, &s->gl_tex);
    glBindTexture(GL_TEXTURE_RECTANGLE, s->gl_tex);
    CGLError cerr = CGLTexImageIOSurface2D(cgl, GL_TEXTURE_RECTANGLE, GL_RGBA16F,
                                           w, h, GL_RGBA, GL_HALF_FLOAT, s->surf, 0);
    if (cerr != kCGLNoError) { release_shared(s); return 0; }

    GLint prev_fbo = 0;
    glGetIntegerv(GL_FRAMEBUFFER_BINDING, &prev_fbo);
    glGenFramebuffers(1, &s->gl_fbo);
    glBindFramebuffer(GL_FRAMEBUFFER, s->gl_fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_RECTANGLE, s->gl_tex, 0);
    glBindFramebuffer(GL_FRAMEBUFFER, (GLuint)prev_fbo);
    s->w = w; s->h = h;
    return s->gl_fbo;
}

int macos_metal_available(void)
{
    return ensure_metal() ? 1 : 0;
}

int macos_metal_framegen_supported(void)
{
    if (!ensure_metal()) return 0;
    if (@available(macOS 26.0, *)) {
        return [MTLFXFrameInterpolatorDescriptor supportsDevice:g_dev] ? 1 : 0;
    }
    return 0;
}

int macos_metal_hdr_supported(SDL_Window* win)
{
    NSWindow* nsw = sdl_nswindow(win);
    NSScreen* scr = nsw ? nsw.screen : [NSScreen mainScreen];
    return scr && scr.maximumExtendedDynamicRangeColorComponentValue > 1.0 ? 1 : 0;
}

void macos_metal_set_active(SDL_Window* win, int active, int hdr)
{
    if (!active) {
        if (g_layer) g_layer.hidden = YES;
        return;
    }
    if (!ensure_metal()) return;
    NSWindow* nsw = sdl_nswindow(win);
    if (!nsw || !nsw.contentView) return;
    NSView* view = nsw.contentView;
    view.wantsLayer = YES;
    if (!g_layer) {
        g_layer = [CAMetalLayer layer];
        g_layer.device = g_dev;
        g_layer.pixelFormat = MTLPixelFormatRGBA16Float;
        g_layer.framebufferOnly = YES;
        g_layer.autoresizingMask = kCALayerWidthSizable | kCALayerHeightSizable;
        [view.layer addSublayer:g_layer];
    }
    g_layer.hidden = NO;
    g_layer.frame = view.bounds;
    g_layer.contentsScale = nsw.backingScaleFactor;
    g_layer.wantsExtendedDynamicRangeContent = hdr ? YES : NO;
    g_layer.developerHUDProperties = g_perf_hud ? @{ @"mode": @"default" } : nil;
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(hdr ? kCGColorSpaceExtendedLinearSRGB : kCGColorSpaceSRGB);
    if (cs) { g_layer.colorspace = cs; CGColorSpaceRelease(cs); }
}

unsigned int macos_metal_game_fbo(int w, int h) { return ensure_shared(&g_game_surf, w, h); }
unsigned int macos_metal_ui_fbo(int w, int h) { return ensure_shared(&g_ui_surf, w, h); }

void macos_metal_present(SDL_Window* win, int game_w, int game_h,
                         int vx, int vy, int vw, int vh, int ww, int wh,
                         int metalfx, int framegen, int hdr,
                         int paper_white, int highlights, int vsync)
{
    (void)framegen;
    if (!g_game_surf.mtl_tex || ww <= 0 || wh <= 0) return;
    macos_metal_set_active(win, 1, hdr);
    if (!g_layer) return;
    g_layer.drawableSize = CGSizeMake(ww, wh);
    g_layer.displaySyncEnabled = vsync ? YES : NO;

    id<CAMetalDrawable> drawable = [g_layer nextDrawable];
    if (!drawable) return;

    id<MTLCommandBuffer> cmd = [g_queue commandBuffer];
    id<MTLTexture> game_src = g_game_surf.mtl_tex;

    if (metalfx && vw > 0 && vh > 0 && (game_w != vw || game_h != vh)) {
        if (!g_scaler || g_scaler_iw != game_w || g_scaler_ih != game_h ||
            g_scaler_ow != vw || g_scaler_oh != vh || g_scaler_hdr != hdr) {
            MTLFXSpatialScalerDescriptor* sd = [[MTLFXSpatialScalerDescriptor alloc] init];
            sd.inputWidth = (NSUInteger)game_w;
            sd.inputHeight = (NSUInteger)game_h;
            sd.outputWidth = (NSUInteger)vw;
            sd.outputHeight = (NSUInteger)vh;
            sd.colorTextureFormat = MTLPixelFormatRGBA16Float;
            sd.outputTextureFormat = MTLPixelFormatRGBA16Float;
            sd.colorProcessingMode = hdr ? MTLFXSpatialScalerColorProcessingModeHDR
                                         : MTLFXSpatialScalerColorProcessingModePerceptual;
            g_scaler = [sd newSpatialScalerWithDevice:g_dev];
            g_scaler_iw = game_w; g_scaler_ih = game_h;
            g_scaler_ow = vw; g_scaler_oh = vh;
            g_scaler_hdr = hdr;
        }
        if (g_scaler) {
            if (!g_upscaled_tex || g_upscaled_w != vw || g_upscaled_h != vh) {
                MTLTextureDescriptor* td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA16Float
                                                                                              width:(NSUInteger)vw
                                                                                             height:(NSUInteger)vh
                                                                                          mipmapped:NO];
                td.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite | MTLTextureUsageRenderTarget;
                td.storageMode = MTLStorageModePrivate;
                g_upscaled_tex = [g_dev newTextureWithDescriptor:td];
                g_upscaled_w = vw; g_upscaled_h = vh;
            }
            if (g_upscaled_tex) {
                g_scaler.colorTexture = game_src;
                g_scaler.outputTexture = g_upscaled_tex;
                g_scaler.inputContentWidth = (NSUInteger)game_w;
                g_scaler.inputContentHeight = (NSUInteger)game_h;
                [g_scaler encodeToCommandBuffer:cmd];
                game_src = g_upscaled_tex;
            }
        }
    }

    MTLRenderPassDescriptor* rp = [MTLRenderPassDescriptor renderPassDescriptor];
    rp.colorAttachments[0].texture = drawable.texture;
    rp.colorAttachments[0].loadAction = MTLLoadActionClear;
    rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    rp.colorAttachments[0].storeAction = MTLStoreActionStore;

    id<MTLRenderCommandEncoder> enc = [cmd renderCommandEncoderWithDescriptor:rp];
    [enc setRenderPipelineState:g_comp_pipe];
    [enc setFragmentTexture:game_src atIndex:0];
    [enc setFragmentTexture:g_ui_surf.mtl_tex ? g_ui_surf.mtl_tex : game_src atIndex:1];

    struct { float rect[4]; float hdr_on, paper, boost, pad; } u;
    u.rect[0] = (float)vx / ww;
    u.rect[1] = (float)(wh - vy - vh) / wh;
    u.rect[2] = (float)vw / ww;
    u.rect[3] = (float)vh / wh;
    u.hdr_on = hdr ? 1.0f : 0.0f;
    u.paper = (paper_white > 0 ? (float)paper_white : 200.0f) / 80.0f;
    u.boost = (highlights > 0 ? (float)highlights : 50.0f) / 25.0f;
    u.pad = 0.0f;
    [enc setFragmentBytes:&u length:sizeof(u) atIndex:0];
    [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
    [enc endEncoding];

    [cmd presentDrawable:drawable];
    [cmd commit];
}

void macos_metal_set_perf_hud(int enabled)
{
    g_perf_hud = enabled ? 1 : 0;
    if (g_layer) {
        g_layer.developerHUDProperties = g_perf_hud ? @{ @"mode": @"default" } : nil;
    }
}

void macos_metal_shutdown(void)
{
    release_shared(&g_game_surf);
    release_shared(&g_ui_surf);
    g_upscaled_tex = nil;
    g_scaler = nil;
    if (g_layer) { [g_layer removeFromSuperlayer]; g_layer = nil; }
    g_comp_pipe = nil;
    g_queue = nil;
    g_dev = nil;
}
