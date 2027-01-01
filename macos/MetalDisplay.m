#import "Mac.h"
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

// SDL owns the window and its Metal layer. The standard renderer also handles
// the multi-pass CRT effects, which use SDL render targets and custom blends.
API_AVAILABLE(macos(26.0))
@interface ThunderDisplay : NSObject
@end

@implementation ThunderDisplay {
    CAMetalLayer *layer;
    id<MTL4CommandQueue> queue;
    id<MTL4CommandAllocator> allocator;
    id<MTL4CommandBuffer> commands;
    id<MTL4ArgumentTable> bindings;
    id<MTLRenderPipelineState> pipeline;
    id<MTLResidencySet> residency;
    id<MTLSharedEvent> finished;
    id<MTLTexture> standard, wideTexture;
    uint64_t frame;
}

- (instancetype)initWithLayer:(CAMetalLayer *)screen {
    if (!(self = [super init])) return nil;
    layer = screen;
    id<MTLDevice> device = layer.device;
    if (![device supportsFamily:MTLGPUFamilyMetal4]) return nil;
    NSURL *url = [NSBundle.mainBundle URLForResource:@"screen" withExtension:@"metallib"];
    if (!url) return nil;
    id<MTLLibrary> library = [device newLibraryWithURL:url error:nil];
    if (!library) return nil;
    MTL4LibraryFunctionDescriptor *vertex = [MTL4LibraryFunctionDescriptor new];
    vertex.library = library;
    vertex.name = @"screenVertex";
    MTL4LibraryFunctionDescriptor *fragment = [MTL4LibraryFunctionDescriptor new];
    fragment.library = library;
    fragment.name = @"screenFragment";
    MTL4RenderPipelineDescriptor *desc = [MTL4RenderPipelineDescriptor new];
    desc.vertexFunctionDescriptor = vertex;
    desc.fragmentFunctionDescriptor = fragment;
    desc.colorAttachments[0].pixelFormat = layer.pixelFormat;
    id<MTL4Compiler> compiler = [device newCompilerWithDescriptor:[MTL4CompilerDescriptor new] error:nil];
    pipeline = [compiler newRenderPipelineStateWithDescriptor:desc compilerTaskOptions:nil error:nil];
    queue = [device newMTL4CommandQueue];
    allocator = [device newCommandAllocator];
    commands = [device newCommandBuffer];
    finished = [device newSharedEvent];
    MTL4ArgumentTableDescriptor *table = [MTL4ArgumentTableDescriptor new];
    table.maxTextureBindCount = 1;
    bindings = [device newArgumentTableWithDescriptor:table error:nil];
    residency = [device newResidencySetWithDescriptor:[MTLResidencySetDescriptor new] error:nil];
    if (!pipeline || !queue || !allocator || !commands || !finished || !bindings || !residency) return nil;
    MTLTextureDescriptor *image = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                                             width:576 height:224 mipmapped:NO];
    image.usage = MTLTextureUsageShaderRead;
    image.storageMode = device.hasUnifiedMemory ? MTLStorageModeShared : MTLStorageModeManaged;
    standard = [device newTextureWithDescriptor:image];
    image.width = 768;
    wideTexture = [device newTextureWithDescriptor:image];
    if (!standard || !wideTexture) return nil;
    [residency addAllocation:standard];
    [residency addAllocation:wideTexture];
    [residency commit];
    [queue addResidencySet:residency];
    [queue addResidencySet:layer.residencySet];
    return self;
}

- (BOOL)present:(const uint32_t *)pixels width:(int)width height:(int)height target:(SDL_FRect)target {
    id<MTLTexture> texture = width == 768 ? wideTexture : standard;
    if (width != texture.width || height != texture.height || target.w <= 0 || target.h <= 0) return NO;
    if (frame && ![finished waitUntilSignaledValue:frame timeoutMS:100]) return NO;
    id<CAMetalDrawable> drawable = [layer nextDrawable];
    if (!drawable) return NO;
    [texture replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0
                withBytes:pixels bytesPerRow:width * sizeof(*pixels)];
    [bindings setTexture:texture.gpuResourceID atIndex:0];
    [allocator reset];
    [commands beginCommandBufferWithAllocator:allocator];
    MTL4RenderPassDescriptor *pass = [MTL4RenderPassDescriptor new];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTL4RenderCommandEncoder> encoder = [commands renderCommandEncoderWithDescriptor:pass];
    if (!encoder) { [commands endCommandBuffer]; return NO; }
    [encoder setViewport:(MTLViewport){target.x, target.y, target.w, target.h, 0, 1}];
    [encoder setRenderPipelineState:pipeline];
    [encoder setArgumentTable:bindings atStages:MTLRenderStageFragment];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
    [commands endCommandBuffer];
    [queue waitForDrawable:drawable];
    id<MTL4CommandBuffer> list[] = {commands};
    [queue commit:list count:1];
    [queue signalDrawable:drawable];
    [drawable present];
    [queue signalEvent:finished value:++frame];
    return YES;
}

- (void)dealloc {
    if (frame) [finished waitUntilSignaledValue:frame timeoutMS:1000];
}
@end

static id display;
static bool tried;
bool mac_metal_present(SDL_Renderer *renderer, const uint32_t *pixels, int width, int height, SDL_FRect target) {
    if (@available(macOS 26.0, *)) {
        @autoreleasepool {
            if (!tried) {
                tried = true;
                CAMetalLayer *layer = (__bridge CAMetalLayer *)SDL_GetRenderMetalLayer(renderer);
                if (layer) display = [[ThunderDisplay alloc] initWithLayer:layer];
                fprintf(stderr, "Rolling Thunder presenter: %s\n", display ? "Metal 4" : "SDL Metal");
            }
            if (display && [(ThunderDisplay *)display present:pixels width:width height:height target:target]) return true;
        }
    }
    return false;
}

void mac_metal_close(void) {
    display = nil;
    tried = false;
}
