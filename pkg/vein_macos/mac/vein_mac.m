#import "vein_mac.h"
#import "vein_pqc.h"
#import <AVFoundation/AVFoundation.h>
#import <AppKit/AppKit.h>
#import <CommonCrypto/CommonCryptor.h>
#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>
#import <CommonCrypto/CommonKeyDerivation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreImage/CoreImage.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <LocalAuthentication/LocalAuthentication.h>
#import <PDFKit/PDFKit.h>
#import <Security/Security.h>
#import <Speech/Speech.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <Vision/Vision.h>
#import <fcntl.h>
#import <math.h>
#import <os/lock.h>
#import <pwd.h>
#import <stdatomic.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <sys/attr.h>
#import <sys/stat.h>
#import <sys/statvfs.h>
#import <sys/vnode.h>
#import <sys/xattr.h>
#import <unistd.h>

static NSString *vein_str_from_bytes(const uint8_t *ptr, size_t len) {
    if (!ptr || len == 0) return @"";
    return [[NSString alloc] initWithBytes:ptr length:len encoding:NSUTF8StringEncoding];
}

static NSURL *vein_find_app_url(NSString *appName) {
    if (appName.length == 0) return nil;
    if ([appName hasPrefix:@"/"]) {
        NSURL *direct = [NSURL fileURLWithPath:appName];
        if ([[NSFileManager defaultManager] fileExistsAtPath:direct.path]) return direct;
    }
    NSString *bundleName = [appName hasSuffix:@".app"] ? appName : [appName stringByAppendingString:@".app"];
    NSArray<NSString *> *roots = @[
        @"/Applications",
        @"/System/Applications",
        @"/System/Applications/Utilities",
        [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]
    ];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *root in roots) {
        NSString *candidate = [root stringByAppendingPathComponent:bundleName];
        if ([fm fileExistsAtPath:candidate]) {
            return [NSURL fileURLWithPath:candidate];
        }
    }
    return nil;
}

static NSString *vein_find_ffmpeg(void) {
    NSArray<NSString *> *cands = @[ @"/opt/homebrew/bin/ffmpeg", @"/usr/local/bin/ffmpeg", @"/usr/bin/ffmpeg" ];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *c in cands) {
        if ([fm isExecutableFileAtPath:c]) return c;
    }
    return nil;
}

static NSString *vein_find_ffprobe(void) {
    NSArray<NSString *> *cands = @[ @"/opt/homebrew/bin/ffprobe", @"/usr/local/bin/ffprobe", @"/usr/bin/ffprobe" ];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *c in cands) {
        if ([fm isExecutableFileAtPath:c]) return c;
    }
    return nil;
}

// ============================================================================
// Local NSEvent Monitor: Right-Click, Middle-Click (tab close), Live Cursor
// ============================================================================
static os_unfair_lock g_rc_lock = OS_UNFAIR_LOCK_INIT;
static bool g_rc_installed = false;
static bool g_rc_pending = false;
static float g_rc_x = 0.0f;
static float g_rc_y = 0.0f;
static bool g_rc_shift = false;
static bool g_mc_pending = false;
static float g_mc_x = 0.0f;
static float g_mc_y = 0.0f;
static float g_cur_x = 0.0f;
static float g_cur_y = 0.0f;
static float g_cur_sx = 0.0f;
static float g_cur_sy = 0.0f;
static bool g_cur_valid = false;
static id g_rc_monitor = nil;

int32_t vein_mac_install_right_click_monitor(void) {
    @autoreleasepool {
        os_unfair_lock_lock(&g_rc_lock);
        if (g_rc_installed) {
            os_unfair_lock_unlock(&g_rc_lock);
            return 0;
        }
        g_rc_installed = true;
        os_unfair_lock_unlock(&g_rc_lock);

        dispatch_block_t install = ^{
            NSEventMask mask = NSEventMaskRightMouseDown | NSEventMaskOtherMouseUp |
                               NSEventMaskMouseMoved | NSEventMaskLeftMouseDragged;
            g_rc_monitor = [NSEvent addLocalMonitorForEventsMatchingMask:mask
                                                                 handler:^NSEvent *(NSEvent *e) {
                NSWindow *win = e.window ?: [NSApp keyWindow];
                if (!win || !win.contentView) return e;
                NSPoint pt = [win.contentView convertPoint:e.locationInWindow fromView:nil];
                CGFloat h = win.contentView.bounds.size.height;
                float lx = (float)pt.x;
                float ly = (float)(h - pt.y);
                NSPoint scr = [NSEvent mouseLocation];
                NSEventType et = e.type;
                if (et == NSEventTypeRightMouseDown) {
                    BOOL shift = (([e modifierFlags] & NSEventModifierFlagShift) != 0);
                    os_unfair_lock_lock(&g_rc_lock);
                    g_rc_x = lx;
                    g_rc_y = ly;
                    g_rc_shift = shift ? true : false;
                    g_rc_pending = true;
                    g_cur_x = lx;
                    g_cur_y = ly;
                    g_cur_sx = (float)scr.x;
                    g_cur_sy = (float)scr.y;
                    g_cur_valid = true;
                    os_unfair_lock_unlock(&g_rc_lock);
                    return nil;
                } else if (et == NSEventTypeOtherMouseUp && e.buttonNumber == 2) {
                    os_unfair_lock_lock(&g_rc_lock);
                    g_mc_x = lx;
                    g_mc_y = ly;
                    g_mc_pending = true;
                    os_unfair_lock_unlock(&g_rc_lock);
                    return e;
                } else {
                    os_unfair_lock_lock(&g_rc_lock);
                    g_cur_x = lx;
                    g_cur_y = ly;
                    g_cur_sx = (float)scr.x;
                    g_cur_sy = (float)scr.y;
                    g_cur_valid = true;
                    os_unfair_lock_unlock(&g_rc_lock);
                    return e;
                }
            }];
        };
        if ([NSThread isMainThread]) {
            install();
        } else {
            dispatch_async(dispatch_get_main_queue(), install);
        }
        return 0;
    }
}

int32_t vein_mac_poll_right_click(float *out_xy, size_t out_xy_len) {
    if (!out_xy || out_xy_len < 2) return 0;
    os_unfair_lock_lock(&g_rc_lock);
    bool has = g_rc_pending;
    if (has) {
        out_xy[0] = g_rc_x;
        out_xy[1] = g_rc_y;
        if (out_xy_len >= 3) {
            out_xy[2] = g_rc_shift ? 1.0f : 0.0f;
        }
        g_rc_pending = false;
    }
    os_unfair_lock_unlock(&g_rc_lock);
    return has ? 1 : 0;
}

int32_t vein_mac_activate_app(void) {
    @autoreleasepool {
        dispatch_block_t act = ^{
            if (!NSApp) return;
            [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
            if (@available(macOS 14.0, *)) {
                [NSApp activate];
            }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            [NSApp activateIgnoringOtherApps:YES];
#pragma clang diagnostic pop
            for (NSWindow *w in [NSApp windows]) {
                if (w.isVisible || !w.isMiniaturized) {
                    [w makeKeyAndOrderFront:nil];
                }
            }
        };
        if ([NSThread isMainThread]) {
            act();
        } else {
            dispatch_async(dispatch_get_main_queue(), act);
        }
        return 0;
    }
}

int32_t vein_mac_poll_middle_click(float *out_xy, size_t out_xy_len) {
    if (!out_xy || out_xy_len < 2) return 0;
    os_unfair_lock_lock(&g_rc_lock);
    bool has = g_mc_pending;
    if (has) {
        out_xy[0] = g_mc_x;
        out_xy[1] = g_mc_y;
        g_mc_pending = false;
    }
    os_unfair_lock_unlock(&g_rc_lock);
    return has ? 1 : 0;
}

int32_t vein_mac_cursor_pos(float *out_xy, size_t out_xy_len) {
    if (!out_xy || out_xy_len < 4) return 0;
    if ([NSThread isMainThread]) {
        @autoreleasepool {
            NSPoint scr = [NSEvent mouseLocation];
            NSWindow *win = [NSApp keyWindow] ?: [NSApp mainWindow];
            if (!win) {
                for (NSWindow *w in [NSApp orderedWindows]) {
                    if (w.isVisible) {
                        win = w;
                        break;
                    }
                }
            }
            if (win && win.contentView) {
                NSPoint winPt = [win convertPointFromScreen:scr];
                NSPoint pt = [win.contentView convertPoint:winPt fromView:nil];
                CGFloat h = win.contentView.bounds.size.height;
                float lx = (float)pt.x;
                float ly = (float)(h - pt.y);
                float sx = (float)scr.x;
                float sy = (float)scr.y;
                os_unfair_lock_lock(&g_rc_lock);
                g_cur_x = lx;
                g_cur_y = ly;
                g_cur_sx = sx;
                g_cur_sy = sy;
                g_cur_valid = true;
                os_unfair_lock_unlock(&g_rc_lock);
                out_xy[0] = lx;
                out_xy[1] = ly;
                out_xy[2] = sx;
                out_xy[3] = sy;
                return 1;
            }
        }
    }
    os_unfair_lock_lock(&g_rc_lock);
    bool ok = g_cur_valid;
    if (ok) {
        out_xy[0] = g_cur_x;
        out_xy[1] = g_cur_y;
        out_xy[2] = g_cur_sx;
        out_xy[3] = g_cur_sy;
    }
    os_unfair_lock_unlock(&g_rc_lock);
    return ok ? 1 : 0;
}

int64_t vein_mac_window_title_at_screen(float sx, float sy,
                                        uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        if (!out_buf || out_cap == 0) return 0;
        NSPoint pt = NSMakePoint((CGFloat)sx, (CGFloat)sy);
        NSArray<NSWindow *> *wins = [NSApp orderedWindows];
        for (NSWindow *w in wins) {
            if (!w.isVisible) continue;
            if (NSPointInRect(pt, w.frame)) {
                NSString *t = w.title ?: @"";
                NSData *utf8 = [t dataUsingEncoding:NSUTF8StringEncoding];
                if (!utf8 || utf8.length == 0) return 0;
                size_t n = utf8.length < out_cap ? utf8.length : out_cap;
                memcpy(out_buf, utf8.bytes, n);
                return (int64_t)n;
            }
        }
        return 0;
    }
}

int64_t vein_mac_window_title_at_screen_excluding(float sx, float sy,
                                                  const uint8_t *ex_ptr, size_t ex_len,
                                                  uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        if (!out_buf || out_cap == 0) return 0;
        NSString *excludeTitle = vein_str_from_bytes(ex_ptr, ex_len);
        NSPoint pt = NSMakePoint((CGFloat)sx, (CGFloat)sy);
        NSArray<NSWindow *> *wins = [NSApp orderedWindows];
        for (NSWindow *w in wins) {
            if (!w.isVisible) continue;
            if (!NSPointInRect(pt, w.frame)) continue;
            NSString *t = w.title ?: @"";
            if ([t isEqualToString:excludeTitle]) continue;
            NSData *utf8 = [t dataUsingEncoding:NSUTF8StringEncoding];
            if (!utf8 || utf8.length == 0) continue;
            size_t n = utf8.length < out_cap ? utf8.length : out_cap;
            memcpy(out_buf, utf8.bytes, n);
            return (int64_t)n;
        }
        return 0;
    }
}

int32_t vein_mac_is_cursor_outside_key_window(void) {
    @autoreleasepool {
        if (![NSThread isMainThread]) return 0;
        NSWindow *win = [NSApp keyWindow];
        if (!win) return 0;
        NSPoint scr = [NSEvent mouseLocation];
        return NSPointInRect(scr, win.frame) ? 0 : 1;
    }
}

int64_t vein_mac_current_username(uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        if (!out_buf || out_cap == 0) return 0;
        NSString *u = NSUserName() ?: @"user";
        NSData *utf8 = [u dataUsingEncoding:NSUTF8StringEncoding];
        if (!utf8 || utf8.length == 0) return 0;
        size_t n = utf8.length < out_cap ? utf8.length : out_cap;
        memcpy(out_buf, utf8.bytes, n);
        return (int64_t)n;
    }
}

// ============================================================================
// Hardware-Accelerated Thumbnail Decoder (ImageIO + AVFoundation + ffmpeg .mkv)
// ============================================================================
static int64_t vein_cgimage_to_rgba(CGImageRef cg, uint8_t *out_rgba, size_t out_cap,
                                    uint32_t *out_wh, size_t out_wh_len) {
    if (!cg || !out_rgba || !out_wh || out_wh_len < 2) return -1;
    size_t w = CGImageGetWidth(cg);
    size_t h = CGImageGetHeight(cg);
    if (w == 0 || h == 0) return -1;
    size_t bytes = w * h * 4u;
    if (bytes > out_cap) return -1;

    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (!cs) cs = CGColorSpaceCreateDeviceRGB();
    memset(out_rgba, 0, bytes);
    CGContextRef ctx = CGBitmapContextCreate(
        out_rgba, w, h, 8, w * 4u, cs,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return -1;
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), cg);
    CGContextRelease(ctx);

    // Unpremultiply alpha into straight-alpha RGBA8 for pkg/ui's Metal uploader
    for (size_t i = 0; i < bytes; i += 4u) {
        uint8_t a = out_rgba[i + 3u];
        if (a > 0 && a < 255) {
            uint32_t inv = (255u * 256u) / (uint32_t)a;
            uint32_t r = ((uint32_t)out_rgba[i + 0u] * inv) >> 8;
            uint32_t g = ((uint32_t)out_rgba[i + 1u] * inv) >> 8;
            uint32_t b = ((uint32_t)out_rgba[i + 2u] * inv) >> 8;
            out_rgba[i + 0u] = (uint8_t)(r > 255u ? 255u : r);
            out_rgba[i + 1u] = (uint8_t)(g > 255u ? 255u : g);
            out_rgba[i + 2u] = (uint8_t)(b > 255u ? 255u : b);
        }
    }
    out_wh[0] = (uint32_t)w;
    out_wh[1] = (uint32_t)h;
    return (int64_t)bytes;
}

static bool vein_is_video_ext(NSString *ext) {
    NSString *e = [ext lowercaseString];
    return [e isEqualToString:@"mp4"] || [e isEqualToString:@"mov"] ||
           [e isEqualToString:@"m4v"] || [e isEqualToString:@"mkv"] ||
           [e isEqualToString:@"webm"] || [e isEqualToString:@"avi"] ||
           [e isEqualToString:@"flv"] || [e isEqualToString:@"ts"] ||
           [e isEqualToString:@"wmv"] || [e isEqualToString:@"mpg"] ||
           [e isEqualToString:@"mpeg"];
}

static int64_t vein_decode_image_data_to_rgba(NSData *imgData, uint32_t max_dim,
                                              uint8_t *out_rgba, size_t out_cap,
                                              uint32_t *out_wh, size_t out_wh_len) {
    if (!imgData || imgData.length == 0) return -1;
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)imgData, NULL);
    if (!src) return -1;
    NSDictionary *opts = @{
        (NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (NSString *)kCGImageSourceThumbnailMaxPixelSize: @(max_dim)
    };
    CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
    if (!cg) {
        cg = CGImageSourceCreateImageAtIndex(src, 0, NULL);
    }
    CFRelease(src);
    if (!cg) return -1;
    int64_t rc = vein_cgimage_to_rgba(cg, out_rgba, out_cap, out_wh, out_wh_len);
    CGImageRelease(cg);
    return rc;
}

static int64_t vein_ffmpeg_decode_to_rgba(NSString *path, NSString *ssArg, uint32_t max_dim,
                                          uint8_t *out_rgba, size_t out_cap,
                                          uint32_t *out_wh, size_t out_wh_len) {
    NSString *ffmpeg = vein_find_ffmpeg();
    if (!ffmpeg || path.length == 0 || max_dim == 0) return -1;
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:ffmpeg];
    NSString *vf = [NSString stringWithFormat:@"scale='min(%u,iw)':'min(%u,ih)':force_original_aspect_ratio=decrease", max_dim, max_dim];
    NSMutableArray<NSString *> *args = [NSMutableArray arrayWithArray:@[ @"-v", @"error" ]];
    if (ssArg && ssArg.length > 0) {
        [args addObject:@"-ss"];
        [args addObject:ssArg];
    }
    [args addObjectsFromArray:@[
        @"-i", path,
        @"-frames:v", @"1",
        @"-vf", vf,
        @"-f", @"image2pipe",
        @"-vcodec", @"png",
        @"-"
    ]];
    task.arguments = args;
    NSPipe *outPipe = [NSPipe pipe];
    task.standardOutput = outPipe;
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    if (![task launchAndReturnError:nil]) return -1;
    NSData *pngData = [[outPipe fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];
    if (!pngData || pngData.length == 0) return -1;
    return vein_decode_image_data_to_rgba(pngData, max_dim, out_rgba, out_cap, out_wh, out_wh_len);
}

static _Atomic uint64_t g_ql_seq = 0;

static int64_t vein_qlmanage_render_rgba(NSString *path, uint32_t max_dim,
                                         uint8_t *out_rgba, size_t out_cap,
                                         uint32_t *out_wh, size_t out_wh_len) {
    if (path.length == 0 || max_dim == 0 || !out_rgba || !out_wh || out_wh_len < 2) return -1;
    uint32_t clamped = max_dim > 2048u ? 2048u : (max_dim < 32u ? 32u : max_dim);
    uint64_t seq = atomic_fetch_add(&g_ql_seq, 1u) + 1u;
    NSString *tmpDir = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"vein-ql-%d-%llu", getpid(), (unsigned long long)seq]];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm createDirectoryAtPath:tmpDir withIntermediateDirectories:YES attributes:nil error:nil]) {
        return -1;
    }

    int64_t rc = -1;
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/qlmanage"];
    task.arguments = @[ @"-t", @"-s", [NSString stringWithFormat:@"%u", clamped], @"-o", tmpDir, path ];
    task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    if ([task launchAndReturnError:nil]) {
        int waited = 0;
        while (task.isRunning && waited < 600) {
            usleep(10000);
            waited++;
        }
        if (task.isRunning) {
            [task terminate];
        } else {
            NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:tmpDir error:nil];
            for (NSString *fname in items) {
                if (![[fname.pathExtension lowercaseString] isEqualToString:@"png"]) continue;
                NSString *pngPath = [tmpDir stringByAppendingPathComponent:fname];
                NSURL *pngUrl = [NSURL fileURLWithPath:pngPath];
                CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)pngUrl, NULL);
                if (!src) continue;
                NSDictionary *opts = @{
                    (NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                    (NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                    (NSString *)kCGImageSourceThumbnailMaxPixelSize: @(clamped)
                };
                CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
                if (!cg) cg = CGImageSourceCreateImageAtIndex(src, 0, NULL);
                CFRelease(src);
                if (cg) {
                    rc = vein_cgimage_to_rgba(cg, out_rgba, out_cap, out_wh, out_wh_len);
                    CGImageRelease(cg);
                    if (rc > 0) break;
                }
            }
        }
    }
    [fm removeItemAtPath:tmpDir error:nil];
    return rc;
}

int64_t vein_mac_qlmanage_thumbnail(const uint8_t *path_ptr, size_t path_len,
                                    uint32_t max_dim,
                                    uint8_t *out_rgba, size_t out_cap,
                                    uint32_t *out_wh, size_t out_wh_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        return vein_qlmanage_render_rgba(path, max_dim, out_rgba, out_cap, out_wh, out_wh_len);
    }
}

int64_t vein_mac_decode_thumbnail(const uint8_t *path_ptr, size_t path_len,
                                  uint32_t max_dim,
                                  uint8_t *out_rgba, size_t out_cap,
                                  uint32_t *out_wh, size_t out_wh_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0 || max_dim == 0) return -1;
        uint32_t clamped = max_dim > 2048u ? 2048u : (max_dim < 32u ? 32u : max_dim);
        NSURL *url = [NSURL fileURLWithPath:path];
        NSString *ext = [path pathExtension];

        if (vein_is_video_ext(ext)) {
            // 1. Fast native AVAssetImageGenerator for Apple-supported formats (.mp4/.mov/.m4v)
            AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
            AVAssetImageGenerator *gen = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
            gen.appliesPreferredTrackTransform = YES;
            gen.maximumSize = CGSizeMake((CGFloat)clamped, (CGFloat)clamped);
            CMTime tm = CMTimeMakeWithSeconds(1.0, 600);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            CGImageRef cg = [gen copyCGImageAtTime:tm actualTime:NULL error:nil];
            if (!cg) {
                cg = [gen copyCGImageAtTime:kCMTimeZero actualTime:NULL error:nil];
            }
#pragma clang diagnostic pop
            if (cg) {
                int64_t rc = vein_cgimage_to_rgba(cg, out_rgba, out_cap, out_wh, out_wh_len);
                CGImageRelease(cg);
                if (rc > 0) return rc;
            }
            // 2. Universal fallback via ffmpeg (.mkv/.webm/.avi/.flv/.ts/.wmv/.mpg)
            int64_t rc = vein_ffmpeg_decode_to_rgba(path, @"00:00:01", clamped, out_rgba, out_cap, out_wh, out_wh_len);
            if (rc > 0) return rc;
            // Retry at 00:00:00 for very short videos (< 1 second)
            return vein_ffmpeg_decode_to_rgba(path, @"00:00:00", clamped, out_rgba, out_cap, out_wh, out_wh_len);
        }

        // 1. Fast hardware-accelerated ImageIO path (PNG/JPEG/HEIC/WebP/AVIF/GIF/TIFF/BMP/JP2/PSD)
        CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
        if (src) {
            NSDictionary *opts = @{
                (NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                (NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                (NSString *)kCGImageSourceThumbnailMaxPixelSize: @(clamped)
            };
            CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
            CFRelease(src);
            if (cg) {
                int64_t rc = vein_cgimage_to_rgba(cg, out_rgba, out_cap, out_wh, out_wh_len);
                CGImageRelease(cg);
                if (rc > 0) return rc;
            }
        }

        // 2. Modern format fallback via ffmpeg (.jxl, .avif, .webp, .psd, etc.)
        int64_t ffRc = vein_ffmpeg_decode_to_rgba(path, nil, clamped, out_rgba, out_cap, out_wh, out_wh_len);
        if (ffRc > 0) return ffRc;

        // 3. Final fallback via macOS QuickLook (.svg, .psd, .jxl, Office, etc.)
        return vein_qlmanage_render_rgba(path, clamped, out_rgba, out_cap, out_wh, out_wh_len);
    }
}

// ============================================================================
// Image Smart Actions: Copy Image & On-Device Vision AI Background Removal
// ============================================================================
int32_t vein_mac_copy_image(const uint8_t *path_ptr, size_t path_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return -1;
        NSImage *img = [[NSImage alloc] initWithContentsOfFile:path];
        if (!img) return -1;
        NSPasteboard *pb = [NSPasteboard generalPasteboard];
        [pb clearContents];
        BOOL ok = [pb writeObjects:@[ img ]];
        return ok ? 0 : -1;
    }
}

int32_t vein_mac_remove_background(const uint8_t *src_ptr, size_t src_len,
                                   const uint8_t *dst_ptr, size_t dst_len) {
    @autoreleasepool {
        NSString *srcPath = vein_str_from_bytes(src_ptr, src_len);
        NSString *dstPath = vein_str_from_bytes(dst_ptr, dst_len);
        if (srcPath.length == 0 || dstPath.length == 0) return -1;
        if (@available(macOS 14.0, *)) {
            NSURL *srcUrl = [NSURL fileURLWithPath:srcPath];
            CIImage *input = [CIImage imageWithContentsOfURL:srcUrl];
            if (!input) return -1;

            VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCIImage:input options:@{}];
            VNGenerateForegroundInstanceMaskRequest *req = [[VNGenerateForegroundInstanceMaskRequest alloc] init];
            NSError *err = nil;
            if (![handler performRequests:@[ req ] error:&err]) return -1;
            VNInstanceMaskObservation *obs = req.results.firstObject;
            if (!obs) return -1;

            CVPixelBufferRef maskBuf = [obs generateMaskedImageOfInstances:obs.allInstances
                                                        fromRequestHandler:handler
                                                      croppedToInstancesExtent:NO
                                                                     error:&err];
            if (!maskBuf) return -1;
            CIImage *outImg = [CIImage imageWithCVPixelBuffer:maskBuf];
            CVPixelBufferRelease(maskBuf);

            CIContext *ctx = [CIContext contextWithOptions:nil];
            CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            NSURL *dstUrl = [NSURL fileURLWithPath:dstPath];
            BOOL ok = [ctx writePNGRepresentationOfImage:outImg
                                                   toURL:dstUrl
                                                  format:kCIFormatRGBA8
                                              colorSpace:cs
                                                 options:@{}
                                                   error:&err];
            CGColorSpaceRelease(cs);
            return ok ? 0 : -1;
        }
        return -1;
    }
}

// ============================================================================
// Built-in Audio Player (AVAudioPlayer) & On-Device Speech Transcription
// ============================================================================
static AVAudioPlayer *g_audio_player = nil;
static NSString *g_audio_path = nil;

int32_t vein_mac_audio_toggle(const uint8_t *path_ptr, size_t path_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return -1;
        if (g_audio_player && g_audio_path && [g_audio_path isEqualToString:path]) {
            if (g_audio_player.isPlaying) {
                [g_audio_player pause];
                return 0;
            } else {
                [g_audio_player play];
                return 1;
            }
        }
        if (g_audio_player) {
            [g_audio_player stop];
            g_audio_player = nil;
            g_audio_path = nil;
        }
        NSError *err = nil;
        AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path] error:&err];
        if (!p || err) return -1;
        [p prepareToPlay];
        if (![p play]) return -1;
        g_audio_player = p;
        g_audio_path = [path copy];
        return 1;
    }
}

int32_t vein_mac_audio_stop(void) {
    @autoreleasepool {
        if (g_audio_player) {
            [g_audio_player stop];
            g_audio_player = nil;
            g_audio_path = nil;
        }
        return 0;
    }
}

int32_t vein_mac_audio_is_playing(void) {
    return (g_audio_player && g_audio_player.isPlaying) ? 1 : 0;
}

int64_t vein_mac_transcribe_audio(const uint8_t *path_ptr, size_t path_len,
                                  uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0 || !out_buf || out_cap == 0) return -1;

        SFSpeechRecognizerAuthorizationStatus st = [SFSpeechRecognizer authorizationStatus];
        if (st == SFSpeechRecognizerAuthorizationStatusNotDetermined) {
            dispatch_semaphore_t authSem = dispatch_semaphore_create(0);
            __block SFSpeechRecognizerAuthorizationStatus granted = SFSpeechRecognizerAuthorizationStatusDenied;
            [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus status) {
                granted = status;
                dispatch_semaphore_signal(authSem);
            }];
            dispatch_semaphore_wait(authSem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)));
            st = granted;
        }
        if (st != SFSpeechRecognizerAuthorizationStatusAuthorized) {
            return -2;
        }

        SFSpeechRecognizer *rec = [[SFSpeechRecognizer alloc] init];
        if (!rec || !rec.isAvailable) return -1;

        NSURL *url = [NSURL fileURLWithPath:path];
        SFSpeechURLRecognitionRequest *req = [[SFSpeechURLRecognitionRequest alloc] initWithURL:url];
        if (rec.supportsOnDeviceRecognition) {
            req.requiresOnDeviceRecognition = YES;
        }

        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        __block NSString *finalText = @"";
        __block bool failed = false;
        [rec recognitionTaskWithRequest:req
                          resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
            if (error) {
                failed = true;
                dispatch_semaphore_signal(sem);
                return;
            }
            if (result) {
                finalText = result.bestTranscription.formattedString ?: @"";
                if (result.isFinal) {
                    dispatch_semaphore_signal(sem);
                }
            }
        }];
        dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25 * NSEC_PER_SEC)));
        if (failed && finalText.length == 0) return -1;

        NSData *utf8 = [finalText dataUsingEncoding:NSUTF8StringEncoding];
        size_t n = utf8.length < out_cap ? utf8.length : out_cap;
        if (n > 0) memcpy(out_buf, utf8.bytes, n);
        return (int64_t)n;
    }
}

// ============================================================================
// Standard File/App/Trash/Clipboard Bridges
// ============================================================================
int64_t vein_mac_trash_item(const uint8_t *path_ptr, size_t path_len,
                            uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return -1;
        NSURL *url = [NSURL fileURLWithPath:path];
        NSURL *resulting = nil;
        NSError *err = nil;
        BOOL ok = [[NSFileManager defaultManager] trashItemAtURL:url resultingItemURL:&resulting error:&err];
        if (!ok) return -1;
        NSString *resPath = resulting ? resulting.path : @"";
        NSData *utf8 = [resPath dataUsingEncoding:NSUTF8StringEncoding];
        size_t n = utf8.length;
        if (out_buf && out_cap > 0 && n > 0) {
            size_t copy_n = n < out_cap ? n : out_cap;
            memcpy(out_buf, utf8.bytes, copy_n);
            return (int64_t)copy_n;
        }
        return 0;
    }
}

int32_t vein_mac_open_path(const uint8_t *path_ptr, size_t path_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return -1;
        NSURL *url = nil;
        if ([path hasPrefix:@"x-apple.systempreferences:"] || [path containsString:@"://"]) {
            url = [NSURL URLWithString:path];
        } else {
            url = [NSURL fileURLWithPath:path];
        }
        if (!url) return -1;
        BOOL ok = [[NSWorkspace sharedWorkspace] openURL:url];
        return ok ? 0 : -1;
    }
}

int32_t vein_mac_open_with_app(const uint8_t *path_ptr, size_t path_len,
                               const uint8_t *app_ptr, size_t app_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        NSString *app = vein_str_from_bytes(app_ptr, app_len);
        if (path.length == 0) return -1;
        NSURL *itemUrl = [NSURL fileURLWithPath:path];
        NSURL *appUrl = vein_find_app_url(app);
        if (!appUrl) {
            BOOL ok = [[NSWorkspace sharedWorkspace] openURL:itemUrl];
            return ok ? 0 : -1;
        }
        NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
        [[NSWorkspace sharedWorkspace] openURLs:@[itemUrl]
                           withApplicationAtURL:appUrl
                                  configuration:cfg
                              completionHandler:nil];
        return 0;
    }
}

int32_t vein_mac_open_in_terminal(const uint8_t *dir_ptr, size_t dir_len,
                                  const uint8_t *term_ptr, size_t term_len) {
    @autoreleasepool {
        NSString *dir = vein_str_from_bytes(dir_ptr, dir_len);
        NSString *term = vein_str_from_bytes(term_ptr, term_len);
        if (dir.length == 0) return -1;
        if (term.length == 0) term = @"Ghostty";
        NSURL *appUrl = vein_find_app_url(term);
        if (!appUrl) appUrl = vein_find_app_url(@"Terminal");
        if (!appUrl) return -1;
        NSURL *dirUrl = [NSURL fileURLWithPath:dir];
        NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
        [[NSWorkspace sharedWorkspace] openURLs:@[dirUrl]
                           withApplicationAtURL:appUrl
                                  configuration:cfg
                              completionHandler:nil];
        return 0;
    }
}

int32_t vein_mac_quick_look(const uint8_t *path_ptr, size_t path_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return -1;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            @autoreleasepool {
                NSTask *task = [[NSTask alloc] init];
                task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/qlmanage"];
                task.arguments = @[@"-p", path];
                task.standardOutput = [NSPipe pipe];
                task.standardError = [NSPipe pipe];
                [task launchAndReturnError:nil];
            }
        });
        return 0;
    }
}

int32_t vein_mac_copy_text(const uint8_t *text_ptr, size_t text_len) {
    @autoreleasepool {
        NSString *text = vein_str_from_bytes(text_ptr, text_len);
        NSPasteboard *pb = [NSPasteboard generalPasteboard];
        [pb clearContents];
        BOOL ok = [pb setString:text forType:NSPasteboardTypeString];
        return ok ? 0 : -1;
    }
}

@interface VeinMenuTarget : NSObject
@property (nonatomic, copy) NSString *chosenId;
- (void)handleSelect:(NSMenuItem *)sender;
@end

@implementation VeinMenuTarget
- (void)handleSelect:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSString class]]) {
        self.chosenId = (NSString *)sender.representedObject;
    }
}
@end

int64_t vein_mac_show_context_menu(const uint8_t *spec_ptr, size_t spec_len,
                                   uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        if (![NSThread isMainThread]) return -1;
        NSString *spec = vein_str_from_bytes(spec_ptr, spec_len);
        if (spec.length == 0) return 0;

        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Vein"];
        menu.autoenablesItems = NO;
        VeinMenuTarget *target = [[VeinMenuTarget alloc] init];

        NSArray<NSString *> *lines = [spec componentsSeparatedByString:@"\n"];
        for (NSString *line in lines) {
            if (line.length == 0) continue;
            if ([line isEqualToString:@"-"]) {
                [menu addItem:[NSMenuItem separatorItem]];
                continue;
            }
            NSArray<NSString *> *parts = [line componentsSeparatedByString:@"\t"];
            if (parts.count < 2) continue;
            NSString *itemId = parts[0];
            NSString *label = parts[1];
            BOOL enabled = parts.count >= 3 ? ![parts[2] isEqualToString:@"0"] : YES;
            NSMenuItem *mi = [[NSMenuItem alloc] initWithTitle:label
                                                        action:@selector(handleSelect:)
                                                 keyEquivalent:@""];
            mi.target = target;
            mi.representedObject = itemId;
            mi.enabled = enabled;
            [menu addItem:mi];
        }

        NSPoint loc = [NSEvent mouseLocation];
        [menu popUpMenuPositioningItem:nil atLocation:loc inView:nil];

        if (!target.chosenId || target.chosenId.length == 0) return 0;
        NSData *utf8 = [target.chosenId dataUsingEncoding:NSUTF8StringEncoding];
        size_t n = utf8.length;
        if (out_buf && out_cap > 0 && n > 0) {
            size_t copy_n = n < out_cap ? n : out_cap;
            memcpy(out_buf, utf8.bytes, copy_n);
            return (int64_t)copy_n;
        }
        return 0;
    }
}

int32_t vein_mac_detect_app_installed(const uint8_t *app_ptr, size_t app_len) {
    @autoreleasepool {
        NSString *app = vein_str_from_bytes(app_ptr, app_len);
        return vein_find_app_url(app) != nil ? 1 : 0;
    }
}

// ============================================================================
// Creation Date (birthtime), Rich ImageIO EXIF/GPS, CommonCrypto Hashes, Base64,
// and On-Device Vision Alt-Text Generation
// ============================================================================
static int64_t vein_copy_nsstring_out(NSString *str, uint8_t *out_buf, size_t out_cap) {
    if (!str || str.length == 0 || !out_buf || out_cap == 0) return 0;
    NSData *utf8 = [str dataUsingEncoding:NSUTF8StringEncoding];
    if (!utf8 || utf8.length == 0) return 0;
    size_t copy_n = utf8.length < out_cap ? utf8.length : out_cap;
    memcpy(out_buf, utf8.bytes, copy_n);
    return (int64_t)copy_n;
}

int64_t vein_mac_file_birthtime_ns(const uint8_t *path_ptr, size_t path_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return 0;
        struct stat st;
        if (lstat(path.fileSystemRepresentation, &st) != 0) return 0;
        int64_t sec = (int64_t)st.st_birthtimespec.tv_sec;
        int64_t nsec = (int64_t)st.st_birthtimespec.tv_nsec;
        if (sec <= 0) return 0;
        return sec * 1000000000LL + nsec;
    }
}

int64_t vein_mac_read_image_metadata(const uint8_t *path_ptr, size_t path_len,
                                     uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0 || !out_buf || out_cap == 0) return 0;
        NSURL *url = [NSURL fileURLWithPath:path];
        CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
        if (!src) return 0;
        CFDictionaryRef cfProps = CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
        CFRelease(src);
        if (!cfProps) return 0;
        NSDictionary *props = (__bridge_transfer NSDictionary *)cfProps;
        NSMutableArray<NSString *> *lines = [NSMutableArray array];

        NSNumber *pw = props[(NSString *)kCGImagePropertyPixelWidth];
        NSNumber *ph = props[(NSString *)kCGImagePropertyPixelHeight];
        if (pw && ph && pw.integerValue > 0 && ph.integerValue > 0) {
            [lines addObject:[NSString stringWithFormat:@"dimensions=%ld × %ld px", (long)pw.integerValue, (long)ph.integerValue]];
        }
        NSNumber *dpiW = props[(NSString *)kCGImagePropertyDPIWidth];
        if (dpiW && dpiW.doubleValue > 0.0) {
            [lines addObject:[NSString stringWithFormat:@"dpi=%.0f DPI", dpiW.doubleValue]];
        }
        NSString *colorModel = props[(NSString *)kCGImagePropertyColorModel];
        NSString *profile = props[(NSString *)kCGImagePropertyProfileName];
        if (profile.length > 0 && colorModel.length > 0) {
            [lines addObject:[NSString stringWithFormat:@"color=%@ (%@)", colorModel, profile]];
        } else if (profile.length > 0) {
            [lines addObject:[NSString stringWithFormat:@"color=%@", profile]];
        } else if (colorModel.length > 0) {
            [lines addObject:[NSString stringWithFormat:@"color=%@", colorModel]];
        }

        NSDictionary *tiff = props[(NSString *)kCGImagePropertyTIFFDictionary];
        if ([tiff isKindOfClass:[NSDictionary class]]) {
            NSString *make = [tiff[(NSString *)kCGImagePropertyTIFFMake] isKindOfClass:[NSString class]] ? tiff[(NSString *)kCGImagePropertyTIFFMake] : @"";
            NSString *model = [tiff[(NSString *)kCGImagePropertyTIFFModel] isKindOfClass:[NSString class]] ? tiff[(NSString *)kCGImagePropertyTIFFModel] : @"";
            make = [make stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            model = [model stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (model.length > 0) {
                if (make.length > 0 && ![model.lowercaseString hasPrefix:make.lowercaseString]) {
                    [lines addObject:[NSString stringWithFormat:@"camera=%@ %@", make, model]];
                } else {
                    [lines addObject:[NSString stringWithFormat:@"camera=%@", model]];
                }
            } else if (make.length > 0) {
                [lines addObject:[NSString stringWithFormat:@"camera=%@", make]];
            }
        }

        NSDictionary *exif = props[(NSString *)kCGImagePropertyExifDictionary];
        if ([exif isKindOfClass:[NSDictionary class]]) {
            NSString *lens = exif[(NSString *)kCGImagePropertyExifLensModel];
            if ([lens isKindOfClass:[NSString class]] && lens.length > 0) {
                [lines addObject:[NSString stringWithFormat:@"lens=%@", lens]];
            }
            NSNumber *focal = exif[(NSString *)kCGImagePropertyExifFocalLength];
            if ([focal isKindOfClass:[NSNumber class]] && focal.doubleValue > 0.0) {
                [lines addObject:[NSString stringWithFormat:@"focal=%.1f mm", focal.doubleValue]];
            }
            NSNumber *fnum = exif[(NSString *)kCGImagePropertyExifFNumber];
            if ([fnum isKindOfClass:[NSNumber class]] && fnum.doubleValue > 0.0) {
                [lines addObject:[NSString stringWithFormat:@"aperture=f/%.1f", fnum.doubleValue]];
            }
            NSNumber *exp = exif[(NSString *)kCGImagePropertyExifExposureTime];
            if ([exp isKindOfClass:[NSNumber class]] && exp.doubleValue > 0.0) {
                double ev = exp.doubleValue;
                if (ev < 1.0) {
                    long denom = (long)llround(1.0 / ev);
                    if (denom > 1) {
                        [lines addObject:[NSString stringWithFormat:@"shutter=1/%ld s", denom]];
                    } else {
                        [lines addObject:[NSString stringWithFormat:@"shutter=%.2f s", ev]];
                    }
                } else {
                    [lines addObject:[NSString stringWithFormat:@"shutter=%.1f s", ev]];
                }
            }
            NSArray *isos = exif[(NSString *)kCGImagePropertyExifISOSpeedRatings];
            if ([isos isKindOfClass:[NSArray class]] && isos.count > 0 && [isos[0] isKindOfClass:[NSNumber class]]) {
                [lines addObject:[NSString stringWithFormat:@"iso=ISO %@", isos[0]]];
            }
            NSString *dt = exif[(NSString *)kCGImagePropertyExifDateTimeOriginal];
            if ([dt isKindOfClass:[NSString class]] && dt.length > 0) {
                [lines addObject:[NSString stringWithFormat:@"date_taken=%@", dt]];
            }
        }

        NSDictionary *gps = props[(NSString *)kCGImagePropertyGPSDictionary];
        if ([gps isKindOfClass:[NSDictionary class]]) {
            NSNumber *lat = gps[(NSString *)kCGImagePropertyGPSLatitude];
            NSNumber *lon = gps[(NSString *)kCGImagePropertyGPSLongitude];
            NSString *latRef = gps[(NSString *)kCGImagePropertyGPSLatitudeRef];
            NSString *lonRef = gps[(NSString *)kCGImagePropertyGPSLongitudeRef];
            if ([lat isKindOfClass:[NSNumber class]] && [lon isKindOfClass:[NSNumber class]]) {
                NSString *ns = ([latRef isKindOfClass:[NSString class]] && latRef.length > 0) ? latRef : @"N";
                NSString *ew = ([lonRef isKindOfClass:[NSString class]] && lonRef.length > 0) ? lonRef : @"E";
                [lines addObject:[NSString stringWithFormat:@"gps=%.4f° %@, %.4f° %@", fabs(lat.doubleValue), ns, fabs(lon.doubleValue), ew]];
            }
        }

        NSString *joined = [lines componentsJoinedByString:@"\n"];
        return vein_copy_nsstring_out(joined, out_buf, out_cap);
    }
}

static void vein_hex_encode(const uint8_t *digest, size_t len, char *out) {
    static const char hex[] = "0123456789abcdef";
    for (size_t i = 0; i < len; i++) {
        out[i * 2u] = hex[(digest[i] >> 4) & 0x0f];
        out[i * 2u + 1u] = hex[digest[i] & 0x0f];
    }
    out[len * 2u] = '\0';
}

int64_t vein_mac_compute_file_hash(const uint8_t *path_ptr, size_t path_len,
                                   const uint8_t *alg_ptr, size_t alg_len,
                                   uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        NSString *alg = [[vein_str_from_bytes(alg_ptr, alg_len) lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (path.length == 0 || !out_buf || out_cap < 32) return -1;

        FILE *fp = fopen(path.fileSystemRepresentation, "rb");
        if (!fp) return -1;

        uint8_t chunk[65536];
        char hexbuf[140];
        size_t hex_len = 0;

        if ([alg isEqualToString:@"sha512"]) {
            CC_SHA512_CTX ctx;
            CC_SHA512_Init(&ctx);
            size_t n = 0;
            while ((n = fread(chunk, 1, sizeof(chunk), fp)) > 0) {
                CC_SHA512_Update(&ctx, chunk, (CC_LONG)n);
            }
            uint8_t digest[CC_SHA512_DIGEST_LENGTH];
            CC_SHA512_Final(digest, &ctx);
            vein_hex_encode(digest, CC_SHA512_DIGEST_LENGTH, hexbuf);
            hex_len = CC_SHA512_DIGEST_LENGTH * 2u;
        } else if ([alg isEqualToString:@"md5"]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            CC_MD5_CTX ctx;
            CC_MD5_Init(&ctx);
            size_t n = 0;
            while ((n = fread(chunk, 1, sizeof(chunk), fp)) > 0) {
                CC_MD5_Update(&ctx, chunk, (CC_LONG)n);
            }
            uint8_t digest[CC_MD5_DIGEST_LENGTH];
            CC_MD5_Final(digest, &ctx);
#pragma clang diagnostic pop
            vein_hex_encode(digest, CC_MD5_DIGEST_LENGTH, hexbuf);
            hex_len = CC_MD5_DIGEST_LENGTH * 2u;
        } else {
            CC_SHA256_CTX ctx;
            CC_SHA256_Init(&ctx);
            size_t n = 0;
            while ((n = fread(chunk, 1, sizeof(chunk), fp)) > 0) {
                CC_SHA256_Update(&ctx, chunk, (CC_LONG)n);
            }
            uint8_t digest[CC_SHA256_DIGEST_LENGTH];
            CC_SHA256_Final(digest, &ctx);
            vein_hex_encode(digest, CC_SHA256_DIGEST_LENGTH, hexbuf);
            hex_len = CC_SHA256_DIGEST_LENGTH * 2u;
        }
        fclose(fp);
        size_t copy_n = hex_len < out_cap ? hex_len : out_cap;
        memcpy(out_buf, hexbuf, copy_n);
        return (int64_t)copy_n;
    }
}

int32_t vein_mac_copy_file_base64(const uint8_t *path_ptr, size_t path_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return -1;
        struct stat st;
        if (stat(path.fileSystemRepresentation, &st) != 0) return -1;
        // Cap at 16 MiB so giant video files don't blow clipboard RAM
        if (st.st_size > 16 * 1024 * 1024) return -2;
        NSData *data = [NSData dataWithContentsOfFile:path];
        if (!data) return -1;
        NSString *b64 = [data base64EncodedStringWithOptions:0];
        if (!b64) return -1;
        NSPasteboard *pb = [NSPasteboard generalPasteboard];
        [pb clearContents];
        return [pb setString:b64 forType:NSPasteboardTypeString] ? 0 : -1;
    }
}

static NSString *vein_humanize_vision_tag(NSString *raw) {
    NSString *s = [raw stringByReplacingOccurrencesOfString:@"_" withString:@" "];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

int64_t vein_mac_generate_alt_text(const uint8_t *path_ptr, size_t path_len,
                                   uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0 || !out_buf || out_cap == 0) return -1;
        NSURL *url = [NSURL fileURLWithPath:path];
        CIImage *ci = [CIImage imageWithContentsOfURL:url];
        if (!ci) return -1;

        VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCIImage:ci options:@{}];
        VNClassifyImageRequest *clsReq = [[VNClassifyImageRequest alloc] init];
        VNRecognizeTextRequest *txtReq = [[VNRecognizeTextRequest alloc] init];
        txtReq.recognitionLevel = VNRequestTextRecognitionLevelFast;
        txtReq.usesLanguageCorrection = YES;
        VNDetectFaceRectanglesRequest *faceReq = [[VNDetectFaceRectanglesRequest alloc] init];

        NSError *err = nil;
        [handler performRequests:@[ clsReq, txtReq, faceReq ] error:&err];

        // Gather top non-generic scene/subject labels (>= 0.25 confidence)
        NSMutableArray<NSString *> *subjects = [NSMutableArray array];
        NSSet<NSString *> *skip = [NSSet setWithArray:@[ @"other", @"structure", @"material", @"adult" ]];
        for (VNClassificationObservation *obs in clsReq.results) {
            if (obs.confidence < 0.25f) break;
            NSString *label = vein_humanize_vision_tag(obs.identifier);
            if (label.length == 0 || [skip containsObject:label.lowercaseString]) continue;
            if (![subjects containsObject:label]) {
                [subjects addObject:label];
                if (subjects.count >= 4) break;
            }
        }

        NSUInteger faces = faceReq.results.count;
        NSMutableArray<NSString *> *ocrLines = [NSMutableArray array];
        for (VNRecognizedTextObservation *obs in txtReq.results) {
            VNRecognizedText *top = [[obs topCandidates:1] firstObject];
            if (!top) continue;
            NSString *t = [top.string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (t.length >= 2) {
                [ocrLines addObject:t];
                if (ocrLines.count >= 4) break;
            }
        }

        // Compose concise, W3C/WCAG-compliant alt text (no "Image of..." or "Picture of..." filler).
        NSMutableString *alt = [NSMutableString string];
        bool looksLikeScreenshot = NO;
        for (NSString *s in subjects) {
            NSString *low = s.lowercaseString;
            if ([low containsString:@"screenshot"] || [low containsString:@"computer"] ||
                [low containsString:@"text"] || [low containsString:@"document"] ||
                [low containsString:@"web"] || [low containsString:@"screen"]) {
                looksLikeScreenshot = YES;
            }
        }

        if (looksLikeScreenshot && ocrLines.count > 0) {
            NSString *excerpt = [[ocrLines componentsJoinedByString:@"; "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (excerpt.length > 110) excerpt = [[excerpt substringToIndex:107] stringByAppendingString:@"..."];
            [alt appendFormat:@"Interface or document showing \"%@\"", excerpt];
        } else {
            if (faces == 1) {
                [alt appendString:@"A person"];
            } else if (faces > 1) {
                [alt appendFormat:@"%lu people", (unsigned long)faces];
            }
            if (subjects.count > 0) {
                NSString *joined = [subjects componentsJoinedByString:@", "];
                if (alt.length > 0) {
                    [alt appendFormat:@" with %@", joined];
                } else {
                    NSString *first = [joined substringToIndex:1].uppercaseString;
                    [alt appendFormat:@"%@%@", first, [joined substringFromIndex:1]];
                }
            } else if (alt.length == 0) {
                CGRect ext = ci.extent;
                NSString *orient = ext.size.width > ext.size.height * 1.15 ? @"Landscape" :
                                   (ext.size.height > ext.size.width * 1.15 ? @"Portrait" : @"Square");
                [alt appendFormat:@"%@ visual (%ld × %ld)", orient, (long)ext.size.width, (long)ext.size.height];
            }
            if (ocrLines.count > 0) {
                NSString *excerpt = [ocrLines componentsJoinedByString:@", "];
                if (excerpt.length > 80) excerpt = [[excerpt substringToIndex:77] stringByAppendingString:@"..."];
                [alt appendFormat:@", featuring text \"%@\"", excerpt];
            }
        }
        if (![alt hasSuffix:@"."]) [alt appendString:@"."];
        return vein_copy_nsstring_out(alt, out_buf, out_cap);
    }
}

// ============================================================================
// Single-Pass Fast Directory Listing via macOS getattrlistbulk() (~100x faster)
// ============================================================================
typedef struct {
    uid_t uid;
    char name[64];
} VeinUidCacheEntry;

static os_unfair_lock g_uid_lock = OS_UNFAIR_LOCK_INIT;
static VeinUidCacheEntry g_uid_cache[64];
static size_t g_uid_count = 0;

static void vein_lookup_username(uid_t uid, char *out, size_t out_cap) {
    os_unfair_lock_lock(&g_uid_lock);
    for (size_t i = 0; i < g_uid_count; i++) {
        if (g_uid_cache[i].uid == uid) {
            snprintf(out, out_cap, "%s", g_uid_cache[i].name);
            os_unfair_lock_unlock(&g_uid_lock);
            return;
        }
    }
    os_unfair_lock_unlock(&g_uid_lock);

    struct passwd pwd;
    struct passwd *pw = NULL;
    char pwbuf[1024];
    char resolved[64];
    if (getpwuid_r(uid, &pwd, pwbuf, sizeof(pwbuf), &pw) == 0 && pw && pw->pw_name && pw->pw_name[0] != '\0') {
        snprintf(resolved, sizeof(resolved), "%s", pw->pw_name);
    } else {
        snprintf(resolved, sizeof(resolved), "%u", (unsigned)uid);
    }
    os_unfair_lock_lock(&g_uid_lock);
    if (g_uid_count < 64) {
        g_uid_cache[g_uid_count].uid = uid;
        snprintf(g_uid_cache[g_uid_count].name, sizeof(g_uid_cache[g_uid_count].name), "%s", resolved);
        g_uid_count++;
    }
    os_unfair_lock_unlock(&g_uid_lock);
    snprintf(out, out_cap, "%s", resolved);
}

static void vein_format_rwx(uint32_t mode, char kind, char out[11]) {
    out[0] = (kind == 'd') ? 'd' : ((kind == 'l') ? 'l' : '-');
    out[1] = (mode & 0400) ? 'r' : '-';
    out[2] = (mode & 0200) ? 'w' : '-';
    out[3] = (mode & 0100) ? 'x' : '-';
    out[4] = (mode & 0040) ? 'r' : '-';
    out[5] = (mode & 0020) ? 'w' : '-';
    out[6] = (mode & 0010) ? 'x' : '-';
    out[7] = (mode & 0004) ? 'r' : '-';
    out[8] = (mode & 0002) ? 'w' : '-';
    out[9] = (mode & 0001) ? 'x' : '-';
    out[10] = '\0';
}

int64_t vein_mac_list_dir_fast(const uint8_t *dir_ptr, size_t dir_len,
                               int32_t show_hidden,
                               uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *dir = vein_str_from_bytes(dir_ptr, dir_len);
        if (dir.length == 0 || !out_buf || out_cap == 0) return -1;
        const char *cdir = dir.fileSystemRepresentation;
        int fd = open(cdir, O_RDONLY | O_DIRECTORY);
        if (fd < 0) return -1;

        struct attrlist al;
        memset(&al, 0, sizeof(al));
        al.bitmapcount = ATTR_BIT_MAP_COUNT;
        al.commonattr = ATTR_CMN_RETURNED_ATTRS |
                        ATTR_CMN_NAME |
                        ATTR_CMN_OBJTYPE |
                        ATTR_CMN_CRTIME |
                        ATTR_CMN_MODTIME |
                        ATTR_CMN_ACCTIME |
                        ATTR_CMN_OWNERID |
                        ATTR_CMN_ACCESSMASK |
                        ATTR_CMN_FLAGS;
        al.fileattr = ATTR_FILE_DATALENGTH;

        size_t bulk_cap = 65536;
        uint8_t *bulk = (uint8_t *)malloc(bulk_cap);
        if (!bulk) {
            close(fd);
            return -1;
        }

        NSMutableData *result = [NSMutableData dataWithCapacity:16384];
        char linebuf[2048];
        char ownerbuf[64];
        char rwx[11];
        char xattrbuf[512];
        char fullpath[2048];

        bool first_batch = true;
        for (;;) {
            int count = getattrlistbulk(fd, &al, bulk, bulk_cap, FSOPT_NOFOLLOW);
            if (count < 0) {
                if (first_batch) {
                    free(bulk);
                    close(fd);
                    return -1;
                }
                break;
            }
            if (count == 0) break;
            first_batch = false;

            const uint8_t *p = bulk;
            for (int i = 0; i < count; i++) {
                uint32_t rec_len = 0;
                memcpy(&rec_len, p, sizeof(rec_len));
                const uint8_t *field = p + sizeof(uint32_t);
                p += rec_len;

                attribute_set_t ret;
                memcpy(&ret, field, sizeof(ret));
                field += sizeof(ret);

                const char *name = "";
                if (ret.commonattr & ATTR_CMN_NAME) {
                    const uint8_t *name_field = field;
                    attrreference_t nref;
                    memcpy(&nref, name_field, sizeof(nref));
                    name = (const char *)(name_field + nref.attr_dataoffset);
                    field += sizeof(nref);
                }

                fsobj_type_t objtype = VNON;
                if (ret.commonattr & ATTR_CMN_OBJTYPE) {
                    memcpy(&objtype, field, sizeof(objtype));
                    field += sizeof(objtype);
                }

                struct timespec crtime = {0, 0};
                if (ret.commonattr & ATTR_CMN_CRTIME) {
                    memcpy(&crtime, field, sizeof(crtime));
                    field += sizeof(crtime);
                }

                struct timespec modtime = {0, 0};
                if (ret.commonattr & ATTR_CMN_MODTIME) {
                    memcpy(&modtime, field, sizeof(modtime));
                    field += sizeof(modtime);
                }

                struct timespec acctime = {0, 0};
                if (ret.commonattr & ATTR_CMN_ACCTIME) {
                    memcpy(&acctime, field, sizeof(acctime));
                    field += sizeof(acctime);
                }

                uid_t uid = 0;
                bool has_owner = (ret.commonattr & ATTR_CMN_OWNERID) != 0;
                if (has_owner) {
                    memcpy(&uid, field, sizeof(uid));
                    field += sizeof(uid);
                }

                uint32_t accessmask = 0;
                bool has_mode = (ret.commonattr & ATTR_CMN_ACCESSMASK) != 0;
                if (has_mode) {
                    memcpy(&accessmask, field, sizeof(accessmask));
                    field += sizeof(accessmask);
                }

                uint32_t flags = 0;
                if (ret.commonattr & ATTR_CMN_FLAGS) {
                    memcpy(&flags, field, sizeof(flags));
                    field += sizeof(flags);
                }

                off_t fsize = 0;
                if (ret.fileattr & ATTR_FILE_DATALENGTH) {
                    memcpy(&fsize, field, sizeof(fsize));
                    field += sizeof(fsize);
                }

                if (!name || name[0] == '\0') continue;

                // Build fullpath once if needed for lstat fallback or folder appearance xattr
                int plen = -1;
                if (!has_owner || !has_mode || objtype == VNON || objtype == VDIR) {
                    if (cdir[0] == '/' && cdir[1] == '\0') {
                        plen = snprintf(fullpath, sizeof(fullpath), "/%s", name);
                    } else {
                        plen = snprintf(fullpath, sizeof(fullpath), "%s/%s", cdir, name);
                    }
                }
                if ((!has_owner || !has_mode || objtype == VNON) && plen > 0 && (size_t)plen < sizeof(fullpath)) {
                    struct stat st;
                    if (lstat(fullpath, &st) == 0) {
                        if (!has_owner) uid = st.st_uid;
                        if (!has_mode) accessmask = (uint32_t)st.st_mode;
                        if (objtype == VNON) {
                            if (S_ISDIR(st.st_mode)) objtype = VDIR;
                            else if (S_ISREG(st.st_mode)) objtype = VREG;
                            else if (S_ISLNK(st.st_mode)) objtype = VLNK;
                        }
                        if (!(ret.commonattr & ATTR_CMN_FLAGS)) flags = st.st_flags;
                        if (!(ret.commonattr & ATTR_CMN_MODTIME)) modtime = st.st_mtimespec;
                        if (!(ret.commonattr & ATTR_CMN_ACCTIME)) acctime = st.st_atimespec;
                        if (!(ret.commonattr & ATTR_CMN_CRTIME)) crtime = st.st_birthtimespec;
                        if (!(ret.fileattr & ATTR_FILE_DATALENGTH) && objtype == VREG) fsize = st.st_size;
                    }
                }

                bool is_hidden = (name[0] == '.') || ((flags & UF_HIDDEN) != 0);
                if (!show_hidden && is_hidden) continue;

                char kind = 'o';
                if (objtype == VDIR) kind = 'd';
                else if (objtype == VREG) kind = 'f';
                else if (objtype == VLNK) kind = 'l';

                int64_t mtime_ns = (int64_t)modtime.tv_sec * 1000000000LL + (int64_t)modtime.tv_nsec;
                int64_t crtime_ns = (crtime.tv_sec > 0) ? ((int64_t)crtime.tv_sec * 1000000000LL + (int64_t)crtime.tv_nsec) : 0LL;
                int64_t atime_ns = (acctime.tv_sec > 0) ? ((int64_t)acctime.tv_sec * 1000000000LL + (int64_t)acctime.tv_nsec) : 0LL;

                vein_lookup_username(uid, ownerbuf, sizeof(ownerbuf));
                uint32_t perm = accessmask & 07777u;
                vein_format_rwx(perm, kind, rwx);

                xattrbuf[0] = '\0';
                if (kind == 'd' && plen > 0 && (size_t)plen < sizeof(fullpath)) {
                    ssize_t xn = getxattr(fullpath, "com.vein.appearance", xattrbuf, sizeof(xattrbuf) - 1, 0, XATTR_NOFOLLOW);
                    if (xn > 0) {
                        xattrbuf[xn] = '\0';
                        for (ssize_t xi = 0; xi < xn; xi++) {
                            if (xattrbuf[xi] == '\t' || xattrbuf[xi] == '\n' || xattrbuf[xi] == '\r') {
                                xattrbuf[xi] = ' ';
                            }
                        }
                    } else {
                        xattrbuf[0] = '\0';
                    }
                }

                int ln = snprintf(
                    linebuf, sizeof(linebuf),
                    "%s\t%c\t%lld\t%lld\t%lld\t%lld\t%s\t%03o\t%s\t%d\t%s\n",
                    name, kind, (long long)(fsize > 0 ? fsize : 0),
                    (long long)mtime_ns, (long long)crtime_ns, (long long)atime_ns,
                    ownerbuf, (unsigned)(perm & 0777u), rwx,
                    is_hidden ? 1 : 0, xattrbuf);
                if (ln > 0 && (size_t)ln < sizeof(linebuf)) {
                    [result appendBytes:linebuf length:(size_t)ln];
                }
            }
        }

        free(bulk);
        close(fd);

        size_t total = result.length;
        if (total == 0) return 0;
        if (total > out_cap) {
            return -(int64_t)total;
        }
        memcpy(out_buf, result.bytes, total);
        return (int64_t)total;
    }
}

int64_t vein_mac_stat_path(const uint8_t *path_ptr, size_t path_len,
                           uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0 || !out_buf || out_cap == 0) return -1;
        const char *cpath = path.fileSystemRepresentation;
        struct stat st;
        if (lstat(cpath, &st) != 0) return -1;

        char kind = 'o';
        if (S_ISDIR(st.st_mode)) kind = 'd';
        else if (S_ISREG(st.st_mode)) kind = 'f';
        else if (S_ISLNK(st.st_mode)) kind = 'l';

        long long fsize = (kind == 'd') ? 0LL : (st.st_size > 0 ? (long long)st.st_size : 0LL);
        int64_t mtime_ns = (int64_t)st.st_mtimespec.tv_sec * 1000000000LL + (int64_t)st.st_mtimespec.tv_nsec;
        int64_t atime_ns = (st.st_atimespec.tv_sec > 0)
            ? ((int64_t)st.st_atimespec.tv_sec * 1000000000LL + (int64_t)st.st_atimespec.tv_nsec)
            : 0LL;

        // Read birthtime via getattrlist (fallback to st_birthtimespec)
        int64_t crtime_ns = 0LL;
        struct attrlist al;
        memset(&al, 0, sizeof(al));
        al.bitmapcount = ATTR_BIT_MAP_COUNT;
        al.commonattr = ATTR_CMN_CRTIME;
        uint8_t crbuf[sizeof(uint32_t) + sizeof(struct timespec)];
        memset(crbuf, 0, sizeof(crbuf));
        if (getattrlist(cpath, &al, crbuf, sizeof(crbuf), FSOPT_NOFOLLOW) == 0) {
            struct timespec crtime = {0, 0};
            memcpy(&crtime, crbuf + sizeof(uint32_t), sizeof(crtime));
            if (crtime.tv_sec > 0) {
                crtime_ns = (int64_t)crtime.tv_sec * 1000000000LL + (int64_t)crtime.tv_nsec;
            }
        }
        if (crtime_ns == 0LL && st.st_birthtimespec.tv_sec > 0) {
            crtime_ns = (int64_t)st.st_birthtimespec.tv_sec * 1000000000LL + (int64_t)st.st_birthtimespec.tv_nsec;
        }

        char ownerbuf[64];
        vein_lookup_username(st.st_uid, ownerbuf, sizeof(ownerbuf));
        uint32_t perm = (uint32_t)(st.st_mode & 07777u);
        char rwx[11];
        vein_format_rwx(perm, kind, rwx);

        NSString *leaf = path.lastPathComponent ?: @"";
        bool is_hidden = [leaf hasPrefix:@"."] || ((st.st_flags & UF_HIDDEN) != 0);

        char linebuf[512];
        int ln = snprintf(
            linebuf, sizeof(linebuf),
            "%c\t%lld\t%lld\t%lld\t%lld\t%s\t%03o\t%s\t%d",
            kind, fsize, (long long)mtime_ns, (long long)crtime_ns, (long long)atime_ns,
            ownerbuf, (unsigned)(perm & 0777u), rwx, is_hidden ? 1 : 0);
        if (ln <= 0 || (size_t)ln >= sizeof(linebuf)) return -1;
        size_t copy_n = (size_t)ln < out_cap ? (size_t)ln : out_cap;
        memcpy(out_buf, linebuf, copy_n);
        return (int64_t)copy_n;
    }
}

int32_t vein_mac_disk_usage(const uint8_t *path_ptr, size_t path_len,
                            uint64_t *out_ft, size_t out_ft_len) {
    @autoreleasepool {
        if (!out_ft || out_ft_len < 2) return -1;
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) path = @"/";
        NSURL *url = [NSURL fileURLWithPath:path];
        NSDictionary *vals = [url resourceValuesForKeys:@[
            NSURLVolumeAvailableCapacityForImportantUsageKey,
            NSURLVolumeAvailableCapacityKey,
            NSURLVolumeTotalCapacityKey
        ] error:nil];
        NSNumber *totalNum = vals[NSURLVolumeTotalCapacityKey];
        NSNumber *freeNum = vals[NSURLVolumeAvailableCapacityForImportantUsageKey] ?: vals[NSURLVolumeAvailableCapacityKey];
        if (totalNum && freeNum && totalNum.unsignedLongLongValue > 0) {
            out_ft[0] = freeNum.unsignedLongLongValue;
            out_ft[1] = totalNum.unsignedLongLongValue;
            return 0;
        }
        struct statvfs st;
        if (statvfs(path.fileSystemRepresentation, &st) != 0) return -1;
        out_ft[0] = (uint64_t)st.f_bavail * (uint64_t)st.f_frsize;
        out_ft[1] = (uint64_t)st.f_blocks * (uint64_t)st.f_frsize;
        return 0;
    }
}

// ============================================================================
// Viewport-Prioritized & Cancellable Async GCD Thumbnail Queue
// ============================================================================
@interface VeinThumbReq : NSObject
@property (nonatomic, copy) NSString *path;
@property (nonatomic, assign) uint32_t maxDim;
@property (nonatomic, assign) uint64_t gen;
@property (nonatomic, assign) BOOL pinned;
@end

@implementation VeinThumbReq
@end

@interface VeinAsyncThumb : NSObject
@property (nonatomic, copy) NSString *path;
@property (nonatomic, assign) uint32_t width;
@property (nonatomic, assign) uint32_t height;
@property (nonatomic, strong) NSData *rgba;
@property (nonatomic, assign) uint64_t gen;
@property (nonatomic, assign) BOOL pinned;
@end

@implementation VeinAsyncThumb
@end

static os_unfair_lock g_thumb_lock = OS_UNFAIR_LOCK_INIT;
static NSMutableArray<VeinThumbReq *> *g_thumb_pending = nil;
static NSMutableSet<NSString *> *g_thumb_inflight = nil;
static NSMutableArray<VeinAsyncThumb *> *g_thumb_ready = nil;
static uint64_t g_thumb_gen = 0;
static int32_t g_thumb_active_workers = 0;
static dispatch_queue_t g_thumb_queue = nil;
static dispatch_semaphore_t g_thumb_sem = nil;

static void vein_thumb_init_once(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        g_thumb_pending = [NSMutableArray array];
        g_thumb_inflight = [NSMutableSet set];
        g_thumb_ready = [NSMutableArray array];
        g_thumb_queue = dispatch_queue_create("com.vein.thumb.decode", DISPATCH_QUEUE_CONCURRENT);
        g_thumb_sem = dispatch_semaphore_create(4);
    });
}

static void vein_thumb_worker_loop(void) {
    for (;;) {
        VeinThumbReq *req = nil;
        NSString *key = nil;

        os_unfair_lock_lock(&g_thumb_lock);
        while (g_thumb_pending.count > 0) {
            VeinThumbReq *cand = g_thumb_pending.firstObject;
            [g_thumb_pending removeObjectAtIndex:0];
            if (!cand.pinned && cand.gen != g_thumb_gen) {
                continue;
            }
            NSString *k = [NSString stringWithFormat:@"%@#%u#%llu#%d",
                           cand.path, cand.maxDim, (unsigned long long)cand.gen, cand.pinned ? 1 : 0];
            if ([g_thumb_inflight containsObject:k]) {
                continue;
            }
            [g_thumb_inflight addObject:k];
            req = cand;
            key = k;
            break;
        }
        if (!req) {
            if (g_thumb_active_workers > 0) g_thumb_active_workers--;
            os_unfair_lock_unlock(&g_thumb_lock);
            return;
        }
        os_unfair_lock_unlock(&g_thumb_lock);

        @autoreleasepool {
            bool stale_before = false;
            if (!req.pinned) {
                os_unfair_lock_lock(&g_thumb_lock);
                stale_before = (req.gen != g_thumb_gen);
                os_unfair_lock_unlock(&g_thumb_lock);
            }
            if (stale_before) {
                os_unfair_lock_lock(&g_thumb_lock);
                [g_thumb_inflight removeObject:key];
                os_unfair_lock_unlock(&g_thumb_lock);
                continue;
            }

            uint32_t clamped = req.maxDim;
            size_t cap = (size_t)clamped * (size_t)clamped * 4u;
            uint8_t *buf = (uint8_t *)malloc(cap);
            uint32_t wh[2] = {0, 0};
            int64_t n = -1;
            if (buf) {
                NSData *utf8 = [req.path dataUsingEncoding:NSUTF8StringEncoding];
                n = vein_mac_decode_thumbnail((const uint8_t *)utf8.bytes, utf8.length,
                                              clamped, buf, cap, wh, 2);
            }

            os_unfair_lock_lock(&g_thumb_lock);
            [g_thumb_inflight removeObject:key];
            bool stale_after = (!req.pinned && req.gen != g_thumb_gen);
            if (stale_after) {
                if (buf) free(buf);
            } else if (g_thumb_ready.count < 64) {
                VeinAsyncThumb *item = [[VeinAsyncThumb alloc] init];
                item.path = req.path;
                item.gen = req.gen;
                item.pinned = req.pinned;
                if (n > 0 && wh[0] > 0 && wh[1] > 0) {
                    item.width = wh[0];
                    item.height = wh[1];
                    item.rgba = [NSData dataWithBytesNoCopy:buf length:(size_t)n freeWhenDone:YES];
                } else {
                    if (buf) free(buf);
                    item.width = 0;
                    item.height = 0;
                    item.rgba = [NSData data];
                }
                if (req.pinned) {
                    [g_thumb_ready insertObject:item atIndex:0];
                } else {
                    [g_thumb_ready addObject:item];
                }
            } else {
                if (buf) free(buf);
            }
            os_unfair_lock_unlock(&g_thumb_lock);
        }
    }
}

static void vein_thumb_spawn_workers_locked(void) {
    while (g_thumb_active_workers < 4 && (NSUInteger)g_thumb_active_workers < g_thumb_pending.count) {
        g_thumb_active_workers++;
        dispatch_async(g_thumb_queue, ^{
            dispatch_semaphore_wait(g_thumb_sem, DISPATCH_TIME_FOREVER);
            vein_thumb_worker_loop();
            dispatch_semaphore_signal(g_thumb_sem);
        });
    }
}

int32_t vein_mac_set_thumbnail_viewport(const uint8_t *paths_ptr, size_t paths_len,
                                        uint32_t max_dim, uint64_t gen) {
    @autoreleasepool {
        vein_thumb_init_once();
        uint32_t clamped = max_dim > 2048u ? 2048u : (max_dim < 32u ? 32u : max_dim);
        NSString *raw = vein_str_from_bytes(paths_ptr, paths_len);
        NSMutableArray<NSString *> *ordered = [NSMutableArray array];
        NSMutableSet<NSString *> *vpSet = [NSMutableSet set];
        if (raw.length > 0) {
            NSArray<NSString *> *lines = [raw componentsSeparatedByString:@"\n"];
            for (NSString *line in lines) {
                if (line.length == 0) continue;
                if (![vpSet containsObject:line]) {
                    [vpSet addObject:line];
                    [ordered addObject:line];
                }
            }
        }

        os_unfair_lock_lock(&g_thumb_lock);
        g_thumb_gen = gen;

        NSMutableArray<VeinThumbReq *> *nextPending = [NSMutableArray arrayWithCapacity:ordered.count + 4];
        for (VeinThumbReq *r in g_thumb_pending) {
            if (r.pinned) [nextPending addObject:r];
        }
        for (NSString *p in ordered) {
            VeinThumbReq *r = [[VeinThumbReq alloc] init];
            r.path = p;
            r.maxDim = clamped;
            r.gen = gen;
            r.pinned = NO;
            [nextPending addObject:r];
        }
        g_thumb_pending = nextPending;

        NSMutableArray<VeinAsyncThumb *> *keptReady = [NSMutableArray arrayWithCapacity:g_thumb_ready.count];
        for (VeinAsyncThumb *item in g_thumb_ready) {
            if (item.pinned || ([vpSet containsObject:item.path] && item.gen == gen)) {
                [keptReady addObject:item];
            }
        }
        g_thumb_ready = keptReady;

        vein_thumb_spawn_workers_locked();
        os_unfair_lock_unlock(&g_thumb_lock);
        return (int32_t)ordered.count;
    }
}

int32_t vein_mac_request_thumbnail(const uint8_t *path_ptr, size_t path_len,
                                   uint32_t max_dim) {
    @autoreleasepool {
        vein_thumb_init_once();
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0 || max_dim == 0) return -1;
        uint32_t clamped = max_dim > 2048u ? 2048u : (max_dim < 32u ? 32u : max_dim);

        os_unfair_lock_lock(&g_thumb_lock);
        NSString *k = [NSString stringWithFormat:@"%@#%u#0#1", path, clamped];
        if ([g_thumb_inflight containsObject:k] || g_thumb_ready.count >= 64) {
            os_unfair_lock_unlock(&g_thumb_lock);
            return 0;
        }
        for (VeinThumbReq *existing in g_thumb_pending) {
            if (existing.pinned && existing.maxDim == clamped && [existing.path isEqualToString:path]) {
                os_unfair_lock_unlock(&g_thumb_lock);
                return 0;
            }
        }
        VeinThumbReq *req = [[VeinThumbReq alloc] init];
        req.path = path;
        req.maxDim = clamped;
        req.gen = 0;
        req.pinned = YES;
        [g_thumb_pending insertObject:req atIndex:0];
        vein_thumb_spawn_workers_locked();
        os_unfair_lock_unlock(&g_thumb_lock);
        return 1;
    }
}

int32_t vein_mac_poll_thumbnail(uint8_t *out_path, size_t out_path_cap,
                                uint8_t *out_rgba, size_t out_rgba_cap,
                                uint32_t *out_meta, size_t out_meta_len) {
    @autoreleasepool {
        vein_thumb_init_once();
        if (!out_path || !out_rgba || !out_meta || out_meta_len < 4) return 0;

        os_unfair_lock_lock(&g_thumb_lock);
        if (g_thumb_ready.count == 0) {
            os_unfair_lock_unlock(&g_thumb_lock);
            return 0;
        }
        VeinAsyncThumb *item = g_thumb_ready.firstObject;
        [g_thumb_ready removeObjectAtIndex:0];
        os_unfair_lock_unlock(&g_thumb_lock);

        NSData *pathData = [item.path dataUsingEncoding:NSUTF8StringEncoding];
        size_t plen = pathData.length < out_path_cap ? pathData.length : out_path_cap;
        if (plen > 0) memcpy(out_path, pathData.bytes, plen);

        size_t rlen = item.rgba.length;
        if (rlen > out_rgba_cap) {
            // Failed to fit buffer — treat as decode miss rather than corrupting memory
            out_meta[0] = (uint32_t)plen;
            out_meta[1] = 0;
            out_meta[2] = 0;
            out_meta[3] = 0;
            return 1;
        }
        if (rlen > 0) memcpy(out_rgba, item.rgba.bytes, rlen);
        out_meta[0] = (uint32_t)plen;
        out_meta[1] = item.width;
        out_meta[2] = item.height;
        out_meta[3] = (uint32_t)rlen;
        return 1;
    }
}

// ============================================================================
// Extended Attributes (Folder Custom Color, Icon & Description)
// ============================================================================
int64_t vein_mac_get_xattr(const uint8_t *path_ptr, size_t path_len,
                           const uint8_t *name_ptr, size_t name_len,
                           uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        NSString *name = vein_str_from_bytes(name_ptr, name_len);
        if (path.length == 0 || name.length == 0 || !out_buf || out_cap == 0) return 0;
        ssize_t n = getxattr(path.fileSystemRepresentation, name.UTF8String, out_buf, out_cap, 0, XATTR_NOFOLLOW);
        return n > 0 ? (int64_t)n : 0;
    }
}

int32_t vein_mac_set_xattr(const uint8_t *path_ptr, size_t path_len,
                           const uint8_t *name_ptr, size_t name_len,
                           const uint8_t *val_ptr, size_t val_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        NSString *name = vein_str_from_bytes(name_ptr, name_len);
        if (path.length == 0 || name.length == 0) return -1;
        if (!val_ptr || val_len == 0) {
            int rc = removexattr(path.fileSystemRepresentation, name.UTF8String, XATTR_NOFOLLOW);
            return (rc == 0 || errno == ENOATTR) ? 0 : -1;
        }
        int rc = setxattr(path.fileSystemRepresentation, name.UTF8String, val_ptr, val_len, 0, XATTR_NOFOLLOW);
        return rc == 0 ? 0 : -1;
    }
}

// ============================================================================
// Encrypted Vault: Touch ID, PBKDF2-SHA256, AES-256-CTR + HMAC-SHA256, Keychain
// ============================================================================
static bool vein_hex_decode(const uint8_t *hex_ptr, size_t hex_len, uint8_t *out, size_t out_len) {
    if (!hex_ptr || hex_len != out_len * 2u) return false;
    for (size_t i = 0; i < out_len; i++) {
        uint8_t hi = hex_ptr[i * 2u];
        uint8_t lo = hex_ptr[i * 2u + 1u];
        int hv = (hi >= '0' && hi <= '9') ? (hi - '0') :
                 (hi >= 'a' && hi <= 'f') ? (hi - 'a' + 10) :
                 (hi >= 'A' && hi <= 'F') ? (hi - 'A' + 10) : -1;
        int lv = (lo >= '0' && lo <= '9') ? (lo - '0') :
                 (lo >= 'a' && lo <= 'f') ? (lo - 'a' + 10) :
                 (lo >= 'A' && lo <= 'F') ? (lo - 'A' + 10) : -1;
        if (hv < 0 || lv < 0) return false;
        out[i] = (uint8_t)((hv << 4) | lv);
    }
    return true;
}

static void vein_derive_subkeys(const uint8_t master[32], uint8_t enc_key[32], uint8_t mac_key[32]) {
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    CC_SHA256_Update(&ctx, master, 32);
    CC_SHA256_Update(&ctx, "vein-enc-v1", 11);
    CC_SHA256_Final(enc_key, &ctx);

    CC_SHA256_Init(&ctx);
    CC_SHA256_Update(&ctx, master, 32);
    CC_SHA256_Update(&ctx, "vein-mac-v1", 11);
    CC_SHA256_Final(mac_key, &ctx);
}

int32_t vein_mac_authenticate_biometrics(const uint8_t *reason_ptr, size_t reason_len) {
    @autoreleasepool {
        NSString *reason = vein_str_from_bytes(reason_ptr, reason_len);
        if (reason.length == 0) reason = @"Unlock your Vein Encrypted Vault";
        LAContext *ctx = [[LAContext alloc] init];
        NSError *err = nil;
        LAPolicy policy = LAPolicyDeviceOwnerAuthenticationWithBiometrics;
        if (![ctx canEvaluatePolicy:policy error:&err]) {
            policy = LAPolicyDeviceOwnerAuthentication;
            err = nil;
            if (![ctx canEvaluatePolicy:policy error:&err]) {
                return -1;
            }
        }
        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        __block BOOL ok = NO;
        [ctx evaluatePolicy:policy localizedReason:reason reply:^(BOOL success, NSError *evalErr) {
            (void)evalErr;
            ok = success;
            dispatch_semaphore_signal(sem);
        }];
        dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30 * NSEC_PER_SEC)));
        return ok ? 1 : 0;
    }
}

int64_t vein_mac_pbkdf2_derive(const uint8_t *pass_ptr, size_t pass_len,
                               const uint8_t *salt_ptr, size_t salt_len,
                               uint8_t *out_buf, size_t out_cap) {
    if (!pass_ptr || !salt_ptr || !out_buf || out_cap < 64) return -1;
    uint8_t salt_bytes[64];
    size_t salt_n = salt_len / 2u;
    if (salt_n == 0 || salt_n > sizeof(salt_bytes)) return -1;
    if (!vein_hex_decode(salt_ptr, salt_n * 2u, salt_bytes, salt_n)) return -1;

    uint8_t derived[32];
    int rc = CCKeyDerivationPBKDF(kCCPBKDF2,
                                  (const char *)pass_ptr, pass_len,
                                  salt_bytes, salt_n,
                                  kCCPRFHmacAlgSHA256,
                                  120000u,
                                  derived, sizeof(derived));
    if (rc != kCCSuccess) return -1;
    char hexbuf[65];
    vein_hex_encode(derived, sizeof(derived), hexbuf);
    memset(derived, 0, sizeof(derived));
    memcpy(out_buf, hexbuf, 64);
    return 64;
}

int64_t vein_mac_random_hex(uint32_t byte_count, uint8_t *out_buf, size_t out_cap) {
    if (byte_count == 0 || byte_count > 64 || !out_buf || out_cap < (size_t)byte_count * 2u) return -1;
    uint8_t raw[64];
    if (SecRandomCopyBytes(kSecRandomDefault, byte_count, raw) != errSecSuccess) return -1;
    char hexbuf[129];
    vein_hex_encode(raw, byte_count, hexbuf);
    memset(raw, 0, sizeof(raw));
    memcpy(out_buf, hexbuf, (size_t)byte_count * 2u);
    return (int64_t)((size_t)byte_count * 2u);
}

static const uint8_t kVeinVaultMagic[8] = { 'V', 'E', 'I', 'N', 'V', '1', 0, 0 };

int32_t vein_mac_vault_encrypt_file(const uint8_t *src_ptr, size_t src_len,
                                    const uint8_t *dst_ptr, size_t dst_len,
                                    const uint8_t *key_ptr, size_t key_len) {
    @autoreleasepool {
        NSString *src = vein_str_from_bytes(src_ptr, src_len);
        NSString *dst = vein_str_from_bytes(dst_ptr, dst_len);
        uint8_t master[32];
        if (src.length == 0 || dst.length == 0 || !vein_hex_decode(key_ptr, key_len, master, 32)) return -1;

        uint8_t enc_key[32], mac_key[32], iv[16];
        vein_derive_subkeys(master, enc_key, mac_key);
        memset(master, 0, sizeof(master));
        if (SecRandomCopyBytes(kSecRandomDefault, sizeof(iv), iv) != errSecSuccess) return -1;

        FILE *in = fopen(src.fileSystemRepresentation, "rb");
        if (!in) return -1;
        FILE *out = fopen(dst.fileSystemRepresentation, "wb");
        if (!out) { fclose(in); return -1; }

        CCCryptorRef cryptor = NULL;
        CCCryptorStatus st = CCCryptorCreateWithMode(
            kCCEncrypt, kCCModeCTR, kCCAlgorithmAES, ccNoPadding,
            iv, enc_key, 32, NULL, 0, 0, kCCModeOptionCTR_BE, &cryptor);
        if (st != kCCSuccess || !cryptor) {
            fclose(in); fclose(out);
            return -1;
        }

        CCHmacContext hmac;
        CCHmacInit(&hmac, kCCHmacAlgSHA256, mac_key, sizeof(mac_key));
        fwrite(kVeinVaultMagic, 1, 8, out);
        fwrite(iv, 1, 16, out);
        CCHmacUpdate(&hmac, kVeinVaultMagic, 8);
        CCHmacUpdate(&hmac, iv, 16);

        uint8_t ibuf[65536];
        uint8_t obuf[65536];
        size_t n = 0;
        bool ok = true;
        while ((n = fread(ibuf, 1, sizeof(ibuf), in)) > 0) {
            size_t moved = 0;
            if (CCCryptorUpdate(cryptor, ibuf, n, obuf, sizeof(obuf), &moved) != kCCSuccess) {
                ok = false;
                break;
            }
            if (moved > 0) {
                if (fwrite(obuf, 1, moved, out) != moved) { ok = false; break; }
                CCHmacUpdate(&hmac, obuf, moved);
            }
        }
        CCCryptorRelease(cryptor);
        fclose(in);

        if (ok) {
            uint8_t tag[CC_SHA256_DIGEST_LENGTH];
            CCHmacFinal(&hmac, tag);
            if (fwrite(tag, 1, sizeof(tag), out) != sizeof(tag)) ok = false;
        }
        fclose(out);
        memset(enc_key, 0, sizeof(enc_key));
        memset(mac_key, 0, sizeof(mac_key));
        if (!ok) {
            unlink(dst.fileSystemRepresentation);
            return -1;
        }
        return 0;
    }
}

int32_t vein_mac_vault_decrypt_file(const uint8_t *src_ptr, size_t src_len,
                                    const uint8_t *dst_ptr, size_t dst_len,
                                    const uint8_t *key_ptr, size_t key_len) {
    @autoreleasepool {
        NSString *src = vein_str_from_bytes(src_ptr, src_len);
        NSString *dst = vein_str_from_bytes(dst_ptr, dst_len);
        uint8_t master[32];
        if (src.length == 0 || dst.length == 0 || !vein_hex_decode(key_ptr, key_len, master, 32)) return -1;

        struct stat stbuf;
        if (stat(src.fileSystemRepresentation, &stbuf) != 0) return -1;
        const size_t header_len = 8 + 16;
        const size_t tag_len = CC_SHA256_DIGEST_LENGTH;
        if ((size_t)stbuf.st_size < header_len + tag_len) return -2;
        size_t ct_len = (size_t)stbuf.st_size - header_len - tag_len;

        uint8_t enc_key[32], mac_key[32];
        vein_derive_subkeys(master, enc_key, mac_key);
        memset(master, 0, sizeof(master));

        FILE *in = fopen(src.fileSystemRepresentation, "rb");
        if (!in) return -1;

        uint8_t header[24];
        if (fread(header, 1, 24, in) != 24 || memcmp(header, kVeinVaultMagic, 8) != 0) {
            fclose(in);
            return -2;
        }
        uint8_t iv[16];
        memcpy(iv, header + 8, 16);

        // Pass 1: Verify HMAC-SHA256 before writing any plaintext
        CCHmacContext hmac;
        CCHmacInit(&hmac, kCCHmacAlgSHA256, mac_key, sizeof(mac_key));
        CCHmacUpdate(&hmac, header, 24);
        uint8_t ibuf[65536];
        size_t rem = ct_len;
        while (rem > 0) {
            size_t want = rem < sizeof(ibuf) ? rem : sizeof(ibuf);
            size_t got = fread(ibuf, 1, want, in);
            if (got != want) { fclose(in); return -2; }
            CCHmacUpdate(&hmac, ibuf, got);
            rem -= got;
        }
        uint8_t file_tag[CC_SHA256_DIGEST_LENGTH];
        uint8_t calc_tag[CC_SHA256_DIGEST_LENGTH];
        if (fread(file_tag, 1, tag_len, in) != tag_len) { fclose(in); return -2; }
        CCHmacFinal(&hmac, calc_tag);
        uint8_t diff = 0;
        for (size_t i = 0; i < tag_len; i++) diff |= (uint8_t)(file_tag[i] ^ calc_tag[i]);
        if (diff != 0) {
            fclose(in);
            memset(enc_key, 0, sizeof(enc_key));
            memset(mac_key, 0, sizeof(mac_key));
            return -2;
        }

        // Pass 2: Authenticated — decrypt ciphertext into dst
        if (fseeko(in, (off_t)header_len, SEEK_SET) != 0) { fclose(in); return -1; }
        FILE *out = fopen(dst.fileSystemRepresentation, "wb");
        if (!out) { fclose(in); return -1; }

        CCCryptorRef cryptor = NULL;
        if (CCCryptorCreateWithMode(kCCDecrypt, kCCModeCTR, kCCAlgorithmAES, ccNoPadding,
                                    iv, enc_key, 32, NULL, 0, 0, kCCModeOptionCTR_BE, &cryptor) != kCCSuccess) {
            fclose(in); fclose(out);
            return -1;
        }

        uint8_t obuf[65536];
        rem = ct_len;
        bool ok = true;
        while (rem > 0) {
            size_t want = rem < sizeof(ibuf) ? rem : sizeof(ibuf);
            size_t got = fread(ibuf, 1, want, in);
            if (got != want) { ok = false; break; }
            size_t moved = 0;
            if (CCCryptorUpdate(cryptor, ibuf, got, obuf, sizeof(obuf), &moved) != kCCSuccess) {
                ok = false; break;
            }
            if (moved > 0 && fwrite(obuf, 1, moved, out) != moved) { ok = false; break; }
            rem -= got;
        }
        CCCryptorRelease(cryptor);
        fclose(in);
        fclose(out);
        memset(enc_key, 0, sizeof(enc_key));
        memset(mac_key, 0, sizeof(mac_key));
        if (!ok) {
            unlink(dst.fileSystemRepresentation);
            return -1;
        }
        return 0;
    }
}

int32_t vein_mac_keychain_set(const uint8_t *acct_ptr, size_t acct_len,
                              const uint8_t *val_ptr, size_t val_len) {
    @autoreleasepool {
        NSString *acct = vein_str_from_bytes(acct_ptr, acct_len);
        if (acct.length == 0) return -1;
        NSDictionary *query = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"com.vein.vault",
            (__bridge id)kSecAttrAccount: acct
        };
        SecItemDelete((__bridge CFDictionaryRef)query);
        if (!val_ptr || val_len == 0) return 0;
        NSData *val = [NSData dataWithBytes:val_ptr length:val_len];
        NSMutableDictionary *add = [query mutableCopy];
        add[(__bridge id)kSecValueData] = val;
        add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
        OSStatus st = SecItemAdd((__bridge CFDictionaryRef)add, NULL);
        return st == errSecSuccess ? 0 : -1;
    }
}

int64_t vein_mac_keychain_get(const uint8_t *acct_ptr, size_t acct_len,
                              uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *acct = vein_str_from_bytes(acct_ptr, acct_len);
        if (acct.length == 0 || !out_buf || out_cap == 0) return 0;
        NSDictionary *query = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"com.vein.vault",
            (__bridge id)kSecAttrAccount: acct,
            (__bridge id)kSecReturnData: @YES,
            (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne
        };
        CFTypeRef res = NULL;
        OSStatus st = SecItemCopyMatching((__bridge CFDictionaryRef)query, &res);
        if (st != errSecSuccess || !res) return 0;
        NSData *data = (__bridge_transfer NSData *)res;
        size_t n = data.length < out_cap ? data.length : out_cap;
        if (n > 0) memcpy(out_buf, data.bytes, n);
        return (int64_t)n;
    }
}

// ============================================================================
// Custom Open With & macOS System Default Apps (UniformTypeIdentifiers)
// ============================================================================
int32_t vein_mac_has_default_app(const uint8_t *path_ptr, size_t path_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return 0;
        NSURL *url = [NSURL fileURLWithPath:path];
        NSURL *app = [[NSWorkspace sharedWorkspace] URLForApplicationToOpenURL:url];
        return app != nil ? 1 : 0;
    }
}

static NSString *vein_sanitize_tsv(NSString *s) {
    if (!s) return @"";
    NSString *r = [s stringByReplacingOccurrencesOfString:@"\t" withString:@" "];
    r = [r stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    r = [r stringByReplacingOccurrencesOfString:@"\r" withString:@" "];
    return r;
}

int64_t vein_mac_list_installed_apps(const uint8_t *file_ptr, size_t file_len,
                                     uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        if (!out_buf || out_cap == 0) return -1;
        NSString *filePath = vein_str_from_bytes(file_ptr, file_len);
        NSMutableDictionary<NSString *, NSDictionary *> *byPath = [NSMutableDictionary dictionary];

        void (^addAppUrl)(NSURL *, BOOL) = ^(NSURL *appUrl, BOOL recommended) {
            if (!appUrl || !appUrl.isFileURL) return;
            NSString *stdPath = [appUrl.standardizedURL.path stringByStandardizingPath];
            if (stdPath.length == 0 || ![stdPath hasSuffix:@".app"]) return;
            NSDictionary *existing = byPath[stdPath];
            if (existing) {
                if (recommended && ![existing[@"rec"] boolValue]) {
                    byPath[stdPath] = @{ @"name": existing[@"name"], @"path": stdPath, @"rec": @YES };
                }
                return;
            }
            NSString *name = [[stdPath lastPathComponent] stringByDeletingPathExtension];
            if (name.length == 0) name = stdPath.lastPathComponent;
            byPath[stdPath] = @{
                @"name": vein_sanitize_tsv(name),
                @"path": vein_sanitize_tsv(stdPath),
                @"rec": @(recommended)
            };
        };

        if (filePath.length > 0) {
            NSURL *fileUrl = [NSURL fileURLWithPath:filePath];
            if (@available(macOS 12.0, *)) {
                NSArray<NSURL *> *recs = [[NSWorkspace sharedWorkspace] URLsForApplicationsToOpenURL:fileUrl];
                for (NSURL *u in recs) addAppUrl(u, YES);
            } else {
                NSURL *defApp = [[NSWorkspace sharedWorkspace] URLForApplicationToOpenURL:fileUrl];
                if (defApp) addAppUrl(defApp, YES);
            }
        }

        NSArray<NSString *> *roots = @[
            @"/Applications",
            @"/Applications/Utilities",
            @"/System/Applications",
            @"/System/Applications/Utilities",
            [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]
        ];
        NSFileManager *fm = [NSFileManager defaultManager];
        for (NSString *root in roots) {
            NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:root error:nil];
            for (NSString *item in items) {
                if (![item hasSuffix:@".app"]) continue;
                NSString *full = [root stringByAppendingPathComponent:item];
                addAppUrl([NSURL fileURLWithPath:full], NO);
            }
        }

        NSArray<NSDictionary *> *sorted = [[byPath allValues] sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            BOOL ra = [a[@"rec"] boolValue];
            BOOL rb = [b[@"rec"] boolValue];
            if (ra != rb) return ra ? NSOrderedAscending : NSOrderedDescending;
            return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
        }];

        NSMutableString *out = [NSMutableString stringWithCapacity:sorted.count * 64u];
        for (NSDictionary *entry in sorted) {
            [out appendFormat:@"%@\t%@\t%d\n",
                entry[@"name"], entry[@"path"], [entry[@"rec"] boolValue] ? 1 : 0];
        }
        NSData *utf8 = [out dataUsingEncoding:NSUTF8StringEncoding];
        size_t total = utf8.length;
        if (total == 0) return 0;
        if (total > out_cap) return -(int64_t)total;
        memcpy(out_buf, utf8.bytes, total);
        return (int64_t)total;
    }
}

int32_t vein_mac_set_system_default_app(const uint8_t *path_or_ext_ptr, size_t len,
                                        const uint8_t *app_ptr, size_t app_len) {
    @autoreleasepool {
        if (@available(macOS 12.0, *)) {
            NSString *raw = [vein_str_from_bytes(path_or_ext_ptr, len)
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            NSString *app = vein_str_from_bytes(app_ptr, app_len);
            if (raw.length == 0 || app.length == 0) return -1;

            NSURL *appUrl = vein_find_app_url(app);
            if (!appUrl) return -1;

            NSString *ext = @"";
            if ([raw containsString:@"/"]) {
                ext = [raw pathExtension];
            } else if ([raw hasPrefix:@"."]) {
                ext = [raw substringFromIndex:1];
            } else if ([raw containsString:@"."]) {
                ext = [raw pathExtension];
            } else {
                ext = raw;
            }
            ext = [[ext stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];

            UTType *utType = nil;
            if (ext.length > 0) {
                utType = [UTType typeWithFilenameExtension:ext];
            } else if ([raw containsString:@"/"]) {
                NSURL *fileUrl = [NSURL fileURLWithPath:raw];
                id val = nil;
                if ([fileUrl getResourceValue:&val forKey:NSURLContentTypeKey error:nil] && [val isKindOfClass:[UTType class]]) {
                    utType = (UTType *)val;
                }
            }
            if (!utType) return -1;

            dispatch_semaphore_t sem = dispatch_semaphore_create(0);
            __block BOOL ok = NO;
            [[NSWorkspace sharedWorkspace] setDefaultApplicationAtURL:appUrl
                                                    toOpenContentType:utType
                                                    completionHandler:^(NSError * _Nullable error) {
                ok = (error == nil);
                dispatch_semaphore_signal(sem);
            }];
            long waited = dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)));
            return (waited == 0 && ok) ? 0 : -1;
        }
        return -1;
    }
}

// ============================================================================
// Post-Quantum Crypto (FIPS 203 ML-KEM-1024), PBKDF2-SHA512, Password & Vault v2
// ============================================================================
static void vein_secure_zero(void *ptr, size_t len) {
    volatile uint8_t *p = (volatile uint8_t *)ptr;
    while (len--) *p++ = 0;
}

int64_t vein_mac_pqc_keygen(uint8_t *out_buf, size_t out_cap) {
    const size_t needed = VEIN_MLKEM1024_EK_BYTES * 2u + 1u + VEIN_MLKEM1024_DK_BYTES * 2u;
    if (!out_buf || out_cap < needed) return -1;
    uint8_t ek[VEIN_MLKEM1024_EK_BYTES];
    uint8_t dk[VEIN_MLKEM1024_DK_BYTES];
    if (vein_pqc_mlkem1024_keygen(ek, dk) != 0) {
        vein_secure_zero(dk, sizeof(dk));
        return -1;
    }
    static const char hex[] = "0123456789abcdef";
    size_t pos = 0;
    for (size_t i = 0; i < VEIN_MLKEM1024_EK_BYTES; i++) {
        out_buf[pos++] = (uint8_t)hex[(ek[i] >> 4) & 0x0f];
        out_buf[pos++] = (uint8_t)hex[ek[i] & 0x0f];
    }
    out_buf[pos++] = '\t';
    for (size_t i = 0; i < VEIN_MLKEM1024_DK_BYTES; i++) {
        out_buf[pos++] = (uint8_t)hex[(dk[i] >> 4) & 0x0f];
        out_buf[pos++] = (uint8_t)hex[dk[i] & 0x0f];
    }
    vein_secure_zero(dk, sizeof(dk));
    return (int64_t)pos;
}

int64_t vein_mac_pqc_encap(const uint8_t *ek_hex, size_t ek_len,
                           uint8_t *out_buf, size_t out_cap) {
    const size_t needed = VEIN_MLKEM1024_CT_BYTES * 2u + 1u + VEIN_MLKEM1024_SS_BYTES * 2u;
    if (!ek_hex || !out_buf || out_cap < needed) return -1;
    uint8_t ek[VEIN_MLKEM1024_EK_BYTES];
    if (!vein_hex_decode(ek_hex, ek_len, ek, sizeof(ek))) return -1;
    uint8_t ct[VEIN_MLKEM1024_CT_BYTES];
    uint8_t ss[VEIN_MLKEM1024_SS_BYTES];
    if (vein_pqc_mlkem1024_encap(ek, ct, ss) != 0) {
        vein_secure_zero(ss, sizeof(ss));
        return -1;
    }
    static const char hex[] = "0123456789abcdef";
    size_t pos = 0;
    for (size_t i = 0; i < VEIN_MLKEM1024_CT_BYTES; i++) {
        out_buf[pos++] = (uint8_t)hex[(ct[i] >> 4) & 0x0f];
        out_buf[pos++] = (uint8_t)hex[ct[i] & 0x0f];
    }
    out_buf[pos++] = '\t';
    for (size_t i = 0; i < VEIN_MLKEM1024_SS_BYTES; i++) {
        out_buf[pos++] = (uint8_t)hex[(ss[i] >> 4) & 0x0f];
        out_buf[pos++] = (uint8_t)hex[ss[i] & 0x0f];
    }
    vein_secure_zero(ss, sizeof(ss));
    return (int64_t)pos;
}

int64_t vein_mac_pqc_decap(const uint8_t *dk_hex, size_t dk_len,
                           const uint8_t *ct_hex, size_t ct_len,
                           uint8_t *out_buf, size_t out_cap) {
    const size_t needed = VEIN_MLKEM1024_SS_BYTES * 2u;
    if (!dk_hex || !ct_hex || !out_buf || out_cap < needed) return -1;
    uint8_t dk[VEIN_MLKEM1024_DK_BYTES];
    uint8_t ct[VEIN_MLKEM1024_CT_BYTES];
    if (!vein_hex_decode(dk_hex, dk_len, dk, sizeof(dk)) ||
        !vein_hex_decode(ct_hex, ct_len, ct, sizeof(ct))) {
        vein_secure_zero(dk, sizeof(dk));
        return -1;
    }
    uint8_t ss[VEIN_MLKEM1024_SS_BYTES];
    int rc = vein_pqc_mlkem1024_decap(dk, ct, ss);
    vein_secure_zero(dk, sizeof(dk));
    if (rc != 0) {
        vein_secure_zero(ss, sizeof(ss));
        return -1;
    }
    char hexbuf[65];
    vein_hex_encode(ss, sizeof(ss), hexbuf);
    vein_secure_zero(ss, sizeof(ss));
    memcpy(out_buf, hexbuf, needed);
    vein_secure_zero(hexbuf, sizeof(hexbuf));
    return (int64_t)needed;
}

int64_t vein_mac_pbkdf2_sha512_derive(const uint8_t *pass_ptr, size_t pass_len,
                                      const uint8_t *salt_ptr, size_t salt_len,
                                      uint8_t *out_buf, size_t out_cap) {
    if (!pass_ptr || !salt_ptr || !out_buf || out_cap < 128u) return -1;
    uint8_t salt_bytes[64];
    size_t salt_n = 0;
    if (salt_len >= 2u && (salt_len % 2u) == 0u && (salt_len / 2u) <= sizeof(salt_bytes) &&
        vein_hex_decode(salt_ptr, salt_len, salt_bytes, salt_len / 2u)) {
        salt_n = salt_len / 2u;
    } else if (salt_len > 0u && salt_len <= sizeof(salt_bytes)) {
        memcpy(salt_bytes, salt_ptr, salt_len);
        salt_n = salt_len;
    } else {
        return -1;
    }

    uint8_t derived[64];
    int rc = CCKeyDerivationPBKDF(kCCPBKDF2,
                                  (const char *)pass_ptr, pass_len,
                                  salt_bytes, salt_n,
                                  kCCPRFHmacAlgSHA512,
                                  600000u,
                                  derived, sizeof(derived));
    if (rc != kCCSuccess) {
        vein_secure_zero(derived, sizeof(derived));
        return -1;
    }
    char hexbuf[129];
    vein_hex_encode(derived, sizeof(derived), hexbuf);
    vein_secure_zero(derived, sizeof(derived));
    memcpy(out_buf, hexbuf, 128u);
    vein_secure_zero(hexbuf, sizeof(hexbuf));
    return 128;
}

static bool vein_rand_uniform(uint32_t bound, uint32_t *out) {
    if (bound == 0) return false;
    uint64_t limit = 0x100000000ULL - (0x100000000ULL % (uint64_t)bound);
    for (int tries = 0; tries < 64; tries++) {
        uint32_t r = 0;
        if (SecRandomCopyBytes(kSecRandomDefault, sizeof(r), &r) != errSecSuccess) return false;
        if ((uint64_t)r < limit) {
            *out = r % bound;
            return true;
        }
    }
    return false;
}

int64_t vein_mac_generate_password(uint32_t length, uint8_t *out_buf, size_t out_cap) {
    if (!out_buf || out_cap == 0) return -1;
    uint32_t n = length < 4u ? 4u : (length > 256u ? 256u : length);
    if ((size_t)n > out_cap) return -1;

    static const char kUpper[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
    static const char kLower[] = "abcdefghijklmnopqrstuvwxyz";
    static const char kDigit[] = "0123456789";
    static const char kSymb[]  = "!@#$%^&*()-_=+[]{}~?";
    static const char kAll[]   = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#$%^&*()-_=+[]{}~?";

    uint8_t pw[256];
    uint32_t idx = 0;
    if (!vein_rand_uniform((uint32_t)(sizeof(kUpper) - 1u), &idx)) return -1;
    pw[0] = (uint8_t)kUpper[idx];
    if (!vein_rand_uniform((uint32_t)(sizeof(kLower) - 1u), &idx)) return -1;
    pw[1] = (uint8_t)kLower[idx];
    if (!vein_rand_uniform((uint32_t)(sizeof(kDigit) - 1u), &idx)) return -1;
    pw[2] = (uint8_t)kDigit[idx];
    if (!vein_rand_uniform((uint32_t)(sizeof(kSymb) - 1u), &idx)) return -1;
    pw[3] = (uint8_t)kSymb[idx];

    for (uint32_t i = 4u; i < n; i++) {
        if (!vein_rand_uniform((uint32_t)(sizeof(kAll) - 1u), &idx)) {
            vein_secure_zero(pw, sizeof(pw));
            return -1;
        }
        pw[i] = (uint8_t)kAll[idx];
    }
    // Unbiased Fisher-Yates shuffle
    for (uint32_t i = n - 1u; i > 0u; i--) {
        uint32_t j = 0;
        if (!vein_rand_uniform(i + 1u, &j)) {
            vein_secure_zero(pw, sizeof(pw));
            return -1;
        }
        uint8_t tmp = pw[i];
        pw[i] = pw[j];
        pw[j] = tmp;
    }
    memcpy(out_buf, pw, n);
    vein_secure_zero(pw, sizeof(pw));
    return (int64_t)n;
}

static const uint8_t kVeinVaultMagicV2[8]    = { 'V', 'A', 'U', 'L', 'T', '2', 0, 0 };
static const uint8_t kVeinVaultMagicV1Alt[8] = { 'V', 'A', 'U', 'L', 'T', '1', 0, 0 };

int32_t vein_mac_vault_encrypt_file_v2(const uint8_t *src_ptr, size_t src_len,
                                       const uint8_t *dst_ptr, size_t dst_len,
                                       const uint8_t *key_ptr, size_t key_len) {
    @autoreleasepool {
        NSString *src = vein_str_from_bytes(src_ptr, src_len);
        NSString *dst = vein_str_from_bytes(dst_ptr, dst_len);
        uint8_t key64[64];
        if (src.length == 0 || dst.length == 0 || !vein_hex_decode(key_ptr, key_len, key64, sizeof(key64))) {
            vein_secure_zero(key64, sizeof(key64));
            return -1;
        }
        uint8_t enc_key[32], mac_key[32], iv[16];
        memcpy(enc_key, key64, 32u);
        memcpy(mac_key, key64 + 32u, 32u);
        vein_secure_zero(key64, sizeof(key64));

        if (SecRandomCopyBytes(kSecRandomDefault, sizeof(iv), iv) != errSecSuccess) {
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -1;
        }

        FILE *in = fopen(src.fileSystemRepresentation, "rb");
        if (!in) {
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -1;
        }
        FILE *out = fopen(dst.fileSystemRepresentation, "wb");
        if (!out) {
            fclose(in);
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -1;
        }

        CCCryptorRef cryptor = NULL;
        CCCryptorStatus st = CCCryptorCreateWithMode(
            kCCEncrypt, kCCModeCTR, kCCAlgorithmAES, ccNoPadding,
            iv, enc_key, 32u, NULL, 0, 0, kCCModeOptionCTR_BE, &cryptor);
        if (st != kCCSuccess || !cryptor) {
            fclose(in); fclose(out);
            unlink(dst.fileSystemRepresentation);
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -1;
        }

        CCHmacContext hmac;
        CCHmacInit(&hmac, kCCHmacAlgSHA512, mac_key, sizeof(mac_key));
        bool ok = (fwrite(kVeinVaultMagicV2, 1, 8, out) == 8) && (fwrite(iv, 1, 16, out) == 16);
        CCHmacUpdate(&hmac, kVeinVaultMagicV2, 8);
        CCHmacUpdate(&hmac, iv, 16);

        uint8_t ibuf[65536];
        uint8_t obuf[65536];
        size_t n = 0;
        while (ok && (n = fread(ibuf, 1, sizeof(ibuf), in)) > 0) {
            size_t moved = 0;
            if (CCCryptorUpdate(cryptor, ibuf, n, obuf, sizeof(obuf), &moved) != kCCSuccess) {
                ok = false;
                break;
            }
            if (moved > 0) {
                if (fwrite(obuf, 1, moved, out) != moved) { ok = false; break; }
                CCHmacUpdate(&hmac, obuf, moved);
            }
        }
        CCCryptorRelease(cryptor);
        fclose(in);

        if (ok) {
            uint8_t tag[CC_SHA512_DIGEST_LENGTH];
            CCHmacFinal(&hmac, tag);
            if (fwrite(tag, 1, sizeof(tag), out) != sizeof(tag)) ok = false;
        }
        fclose(out);
        vein_secure_zero(enc_key, sizeof(enc_key));
        vein_secure_zero(mac_key, sizeof(mac_key));
        if (!ok) {
            unlink(dst.fileSystemRepresentation);
            return -1;
        }
        return 0;
    }
}

int32_t vein_mac_vault_decrypt_file_v2(const uint8_t *src_ptr, size_t src_len,
                                       const uint8_t *dst_ptr, size_t dst_len,
                                       const uint8_t *key_ptr, size_t key_len) {
    @autoreleasepool {
        NSString *src = vein_str_from_bytes(src_ptr, src_len);
        NSString *dst = vein_str_from_bytes(dst_ptr, dst_len);
        if (src.length == 0 || dst.length == 0) return -1;

        struct stat stbuf;
        if (stat(src.fileSystemRepresentation, &stbuf) != 0) return -1;
        if ((size_t)stbuf.st_size < 24u) return -2;

        FILE *in = fopen(src.fileSystemRepresentation, "rb");
        if (!in) return -1;
        uint8_t header[24];
        if (fread(header, 1, 24, in) != 24) {
            fclose(in);
            return -2;
        }

        // Fall back to v1 decrypt if file has VEINV1 or VAULT1 magic
        if (memcmp(header, kVeinVaultMagic, 8) == 0) {
            fclose(in);
            size_t v1_klen = key_len >= 64u ? 64u : key_len;
            return vein_mac_vault_decrypt_file(src_ptr, src_len, dst_ptr, dst_len, key_ptr, v1_klen);
        }
        bool is_v1_alt = (memcmp(header, kVeinVaultMagicV1Alt, 8) == 0);
        bool is_v2 = (memcmp(header, kVeinVaultMagicV2, 8) == 0);
        if (!is_v1_alt && !is_v2) {
            fclose(in);
            return -2;
        }

        uint8_t enc_key[32], mac_key[32];
        size_t tag_len = is_v2 ? CC_SHA512_DIGEST_LENGTH : CC_SHA256_DIGEST_LENGTH;
        if (is_v2) {
            uint8_t key64[64];
            if (!vein_hex_decode(key_ptr, key_len, key64, sizeof(key64))) {
                fclose(in);
                vein_secure_zero(key64, sizeof(key64));
                return -1;
            }
            memcpy(enc_key, key64, 32u);
            memcpy(mac_key, key64 + 32u, 32u);
            vein_secure_zero(key64, sizeof(key64));
        } else {
            uint8_t master[32];
            size_t v1_klen = key_len >= 64u ? 64u : key_len;
            if (!vein_hex_decode(key_ptr, v1_klen, master, sizeof(master))) {
                fclose(in);
                vein_secure_zero(master, sizeof(master));
                return -1;
            }
            vein_derive_subkeys(master, enc_key, mac_key);
            vein_secure_zero(master, sizeof(master));
        }

        const size_t header_len = 24u;
        if ((size_t)stbuf.st_size < header_len + tag_len) {
            fclose(in);
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -2;
        }
        size_t ct_len = (size_t)stbuf.st_size - header_len - tag_len;
        uint8_t iv[16];
        memcpy(iv, header + 8, 16);

        // Pass 1: Constant-time HMAC verification before writing any plaintext
        CCHmacContext hmac;
        CCHmacInit(&hmac, is_v2 ? kCCHmacAlgSHA512 : kCCHmacAlgSHA256, mac_key, sizeof(mac_key));
        CCHmacUpdate(&hmac, header, 24);
        uint8_t ibuf[65536];
        size_t rem = ct_len;
        while (rem > 0) {
            size_t want = rem < sizeof(ibuf) ? rem : sizeof(ibuf);
            size_t got = fread(ibuf, 1, want, in);
            if (got != want) {
                fclose(in);
                vein_secure_zero(enc_key, sizeof(enc_key));
                vein_secure_zero(mac_key, sizeof(mac_key));
                return -2;
            }
            CCHmacUpdate(&hmac, ibuf, got);
            rem -= got;
        }
        uint8_t file_tag[CC_SHA512_DIGEST_LENGTH];
        uint8_t calc_tag[CC_SHA512_DIGEST_LENGTH];
        if (fread(file_tag, 1, tag_len, in) != tag_len) {
            fclose(in);
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -2;
        }
        CCHmacFinal(&hmac, calc_tag);
        uint8_t diff = 0;
        for (size_t i = 0; i < tag_len; i++) diff |= (uint8_t)(file_tag[i] ^ calc_tag[i]);
        if (diff != 0) {
            fclose(in);
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -2;
        }

        // Pass 2: Authenticated — decrypt ciphertext into dst
        if (fseeko(in, (off_t)header_len, SEEK_SET) != 0) {
            fclose(in);
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -1;
        }
        FILE *out = fopen(dst.fileSystemRepresentation, "wb");
        if (!out) {
            fclose(in);
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -1;
        }

        CCCryptorRef cryptor = NULL;
        if (CCCryptorCreateWithMode(kCCDecrypt, kCCModeCTR, kCCAlgorithmAES, ccNoPadding,
                                    iv, enc_key, 32u, NULL, 0, 0, kCCModeOptionCTR_BE, &cryptor) != kCCSuccess) {
            fclose(in); fclose(out);
            unlink(dst.fileSystemRepresentation);
            vein_secure_zero(enc_key, sizeof(enc_key));
            vein_secure_zero(mac_key, sizeof(mac_key));
            return -1;
        }

        uint8_t obuf[65536];
        rem = ct_len;
        bool ok = true;
        while (rem > 0) {
            size_t want = rem < sizeof(ibuf) ? rem : sizeof(ibuf);
            size_t got = fread(ibuf, 1, want, in);
            if (got != want) { ok = false; break; }
            size_t moved = 0;
            if (CCCryptorUpdate(cryptor, ibuf, got, obuf, sizeof(obuf), &moved) != kCCSuccess) {
                ok = false; break;
            }
            if (moved > 0 && fwrite(obuf, 1, moved, out) != moved) { ok = false; break; }
            rem -= got;
        }
        CCCryptorRelease(cryptor);
        fclose(in);
        fclose(out);
        vein_secure_zero(enc_key, sizeof(enc_key));
        vein_secure_zero(mac_key, sizeof(mac_key));
        if (!ok) {
            unlink(dst.fileSystemRepresentation);
            return -1;
        }
        return 0;
    }
}

// ============================================================================
// Native PDF Rendering (PDFKit / CoreGraphics)
// ============================================================================
uint64_t vein_mac_pdf_page_count(const uint8_t *path_ptr, size_t path_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return 0;
        NSURL *url = [NSURL fileURLWithPath:path];
        PDFDocument *doc = [[PDFDocument alloc] initWithURL:url];
        if (doc && doc.pageCount > 0) {
            return (uint64_t)doc.pageCount;
        }
        CGPDFDocumentRef cgdoc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)url);
        if (!cgdoc) return 0;
        size_t count = CGPDFDocumentGetNumberOfPages(cgdoc);
        CGPDFDocumentRelease(cgdoc);
        return (uint64_t)count;
    }
}

int64_t vein_mac_render_pdf_page(const uint8_t *path_ptr, size_t path_len,
                                 uint64_t page_idx, uint32_t max_dim,
                                 uint8_t *out_rgba, size_t out_cap,
                                 uint32_t *out_wh, size_t out_wh_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0 || max_dim == 0 || !out_rgba || !out_wh || out_wh_len < 2) return -1;
        uint32_t clamped = max_dim > 2048u ? 2048u : (max_dim < 32u ? 32u : max_dim);
        NSURL *url = [NSURL fileURLWithPath:path];

        PDFDocument *doc = [[PDFDocument alloc] initWithURL:url];
        if (!doc || page_idx >= (uint64_t)doc.pageCount) return -1;
        PDFPage *page = [doc pageAtIndex:(NSUInteger)page_idx];
        if (!page) return -1;

        PDFDisplayBox box = kPDFDisplayBoxCropBox;
        CGRect bounds = [page boundsForBox:box];
        if (bounds.size.width <= 0.0 || bounds.size.height <= 0.0) {
            box = kPDFDisplayBoxMediaBox;
            bounds = [page boundsForBox:box];
        }
        NSInteger rot = ((page.rotation % 360) + 360) % 360;
        CGFloat srcW = (rot == 90 || rot == 270) ? bounds.size.height : bounds.size.width;
        CGFloat srcH = (rot == 90 || rot == 270) ? bounds.size.width : bounds.size.height;
        if (srcW <= 0.0 || srcH <= 0.0) return -1;

        CGFloat scale = (CGFloat)clamped / (srcW > srcH ? srcW : srcH);
        size_t w = (size_t)llround(srcW * scale);
        size_t h = (size_t)llround(srcH * scale);
        if (w < 1u) w = 1u;
        if (h < 1u) h = 1u;
        if (w > clamped) w = clamped;
        if (h > clamped) h = clamped;
        if (w * h * 4u > out_cap) return -1;

        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        if (!cs) cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(
            NULL, w, h, 8, w * 4u, cs,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(cs);
        if (!ctx) return -1;

        CGContextSetRGBFillColor(ctx, 1.0, 1.0, 1.0, 1.0);
        CGContextFillRect(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h));
        CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
        CGContextSetShouldAntialias(ctx, true);
        CGContextSetShouldSmoothFonts(ctx, true);
        CGContextScaleCTM(ctx, (CGFloat)w / srcW, (CGFloat)h / srcH);
        [page drawWithBox:box toContext:ctx];

        CGImageRef img = CGBitmapContextCreateImage(ctx);
        CGContextRelease(ctx);
        if (!img) return -1;

        int64_t rc = vein_cgimage_to_rgba(img, out_rgba, out_cap, out_wh, out_wh_len);
        CGImageRelease(img);
        return rc;
    }
}

// ============================================================================
// Video Metadata, Frame Scrubbing & Audio Playback
// ============================================================================
static NSString *vein_fourcc_to_codec(FourCharCode fcc) {
    char c[5];
    c[0] = (char)((fcc >> 24) & 0xff);
    c[1] = (char)((fcc >> 16) & 0xff);
    c[2] = (char)((fcc >> 8) & 0xff);
    c[3] = (char)(fcc & 0xff);
    c[4] = '\0';
    for (int i = 0; i < 4; i++) {
        if ((unsigned char)c[i] < 0x20 || (unsigned char)c[i] > 0x7e) c[i] = ' ';
    }
    NSString *s = [[NSString stringWithUTF8String:c]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([s isEqualToString:@"avc1"] || [s isEqualToString:@"avc3"]) return @"h264";
    if ([s isEqualToString:@"hvc1"] || [s isEqualToString:@"hev1"]) return @"hevc";
    if ([s isEqualToString:@"av01"]) return @"av1";
    if ([s isEqualToString:@"vp09"]) return @"vp9";
    return s.length > 0 ? s : @"unknown";
}

int64_t vein_mac_video_info(const uint8_t *path_ptr, size_t path_len,
                            uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0 || !out_buf || out_cap == 0) return -1;
        NSURL *url = [NSURL fileURLWithPath:path];

        // 1. Native AVURLAsset path (.mp4/.mov/.m4v)
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url
                                                options:@{ AVURLAssetPreferPreciseDurationAndTimingKey: @YES }];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        CMTime dur = asset.duration;
        NSArray<AVAssetTrack *> *vtracks = [asset tracksWithMediaType:AVMediaTypeVideo];
#pragma clang diagnostic pop
        if (vtracks.count > 0) {
            AVAssetTrack *trk = vtracks.firstObject;
            double sec = CMTIME_IS_NUMERIC(dur) ? CMTimeGetSeconds(dur) : 0.0;
            uint64_t dur_ms = (sec > 0.0 && !isnan(sec) && !isinf(sec)) ? (uint64_t)llround(sec * 1000.0) : 0u;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            CGSize sz = CGSizeApplyAffineTransform(trk.naturalSize, trk.preferredTransform);
            NSArray *descs = trk.formatDescriptions;
#pragma clang diagnostic pop
            uint32_t w = (uint32_t)llround(fabs(sz.width));
            uint32_t h = (uint32_t)llround(fabs(sz.height));
            NSString *codec = @"unknown";
            if (descs.count > 0) {
                CMFormatDescriptionRef fd = (__bridge CMFormatDescriptionRef)descs.firstObject;
                if (fd) {
                    codec = vein_fourcc_to_codec(CMFormatDescriptionGetMediaSubType(fd));
                }
            }
            if (w > 0 && h > 0) {
                NSString *line = [NSString stringWithFormat:@"%llu\t%u\t%u\t%@",
                                  (unsigned long long)dur_ms, w, h, vein_sanitize_tsv(codec)];
                return vein_copy_nsstring_out(line, out_buf, out_cap);
            }
        }

        // 2. Fallback via ffprobe (.mkv/.webm/.avi/.flv/.ts/.wmv/.mpg)
        NSString *ffprobe = vein_find_ffprobe();
        if (!ffprobe) return 0;
        NSTask *task = [[NSTask alloc] init];
        task.executableURL = [NSURL fileURLWithPath:ffprobe];
        task.arguments = @[
            @"-v", @"error",
            @"-select_streams", @"v:0",
            @"-show_entries", @"format=duration:stream=width,height,codec_name",
            @"-of", @"default=noprint_wrappers=1",
            path
        ];
        NSPipe *outPipe = [NSPipe pipe];
        task.standardOutput = outPipe;
        task.standardError = [NSFileHandle fileHandleWithNullDevice];
        if (![task launchAndReturnError:nil]) return 0;
        NSData *raw = [[outPipe fileHandleForReading] readDataToEndOfFile];
        [task waitUntilExit];
        if (!raw || raw.length == 0) return 0;

        NSString *txt = [[NSString alloc] initWithData:raw encoding:NSUTF8StringEncoding];
        if (!txt || txt.length == 0) return 0;
        uint64_t dur_ms = 0;
        uint32_t w = 0, h = 0;
        NSString *codec = @"unknown";
        for (NSString *line in [txt componentsSeparatedByString:@"\n"]) {
            NSRange eq = [line rangeOfString:@"="];
            if (eq.location == NSNotFound) continue;
            NSString *k = [[line substringToIndex:eq.location]
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            NSString *v = [[line substringFromIndex:eq.location + 1]
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([k isEqualToString:@"width"] && w == 0) {
                long long pv = [v longLongValue];
                if (pv > 0) w = (uint32_t)pv;
            } else if ([k isEqualToString:@"height"] && h == 0) {
                long long pv = [v longLongValue];
                if (pv > 0) h = (uint32_t)pv;
            } else if ([k isEqualToString:@"codec_name"] && v.length > 0 && [codec isEqualToString:@"unknown"]) {
                codec = v;
            } else if ([k isEqualToString:@"duration"] && dur_ms == 0) {
                double d = [v doubleValue];
                if (d > 0.0 && !isnan(d) && !isinf(d)) {
                    dur_ms = (uint64_t)llround(d * 1000.0);
                }
            }
        }
        if (dur_ms == 0 && w == 0 && h == 0) return 0;
        NSString *res = [NSString stringWithFormat:@"%llu\t%u\t%u\t%@",
                         (unsigned long long)dur_ms, w, h, vein_sanitize_tsv(codec)];
        return vein_copy_nsstring_out(res, out_buf, out_cap);
    }
}

int64_t vein_mac_video_decode_frame(const uint8_t *path_ptr, size_t path_len,
                                    uint64_t time_ms, uint32_t max_dim,
                                    uint8_t *out_rgba, size_t out_cap,
                                    uint32_t *out_wh, size_t out_wh_len) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0 || max_dim == 0 || !out_rgba || !out_wh || out_wh_len < 2) return -1;
        uint32_t clamped = max_dim > 2048u ? 2048u : (max_dim < 32u ? 32u : max_dim);
        NSURL *url = [NSURL fileURLWithPath:path];

        // 1. Native AVAssetImageGenerator with tight scrub tolerances
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url
                                                options:@{ AVURLAssetPreferPreciseDurationAndTimingKey: @YES }];
        AVAssetImageGenerator *gen = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
        gen.appliesPreferredTrackTransform = YES;
        gen.maximumSize = CGSizeMake((CGFloat)clamped, (CGFloat)clamped);
        gen.requestedTimeToleranceBefore = CMTimeMake(33, 1000);
        gen.requestedTimeToleranceAfter = CMTimeMake(33, 1000);
        CMTime tm = CMTimeMake((int64_t)time_ms, 1000);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        CGImageRef cg = [gen copyCGImageAtTime:tm actualTime:NULL error:nil];
        if (!cg) {
            gen.requestedTimeToleranceBefore = kCMTimePositiveInfinity;
            gen.requestedTimeToleranceAfter = kCMTimePositiveInfinity;
            cg = [gen copyCGImageAtTime:tm actualTime:NULL error:nil];
        }
#pragma clang diagnostic pop
        if (cg) {
            int64_t rc = vein_cgimage_to_rgba(cg, out_rgba, out_cap, out_wh, out_wh_len);
            CGImageRelease(cg);
            if (rc > 0) return rc;
        }

        // 2. Universal ffmpeg frame decode fallback (.mkv/.webm/.avi/.flv/.ts/.wmv/.mpg)
        NSString *ssArg = [NSString stringWithFormat:@"%.3f", (double)time_ms / 1000.0];
        int64_t rc = vein_ffmpeg_decode_to_rgba(path, ssArg, clamped, out_rgba, out_cap, out_wh, out_wh_len);
        if (rc > 0) return rc;
        if (time_ms > 0) {
            return vein_ffmpeg_decode_to_rgba(path, @"0", clamped, out_rgba, out_cap, out_wh, out_wh_len);
        }
        return -1;
    }
}

static os_unfair_lock g_vid_audio_lock = OS_UNFAIR_LOCK_INIT;
static AVPlayer *g_vid_player = nil;
static NSString *g_vid_player_path = nil;

int32_t vein_mac_video_audio_play(const uint8_t *path_ptr, size_t path_len, uint64_t time_ms) {
    @autoreleasepool {
        NSString *path = vein_str_from_bytes(path_ptr, path_len);
        if (path.length == 0) return 0;

        os_unfair_lock_lock(&g_vid_audio_lock);
        if (!g_vid_player || !g_vid_player_path || ![g_vid_player_path isEqualToString:path]) {
            if (g_vid_player) {
                [g_vid_player pause];
                g_vid_player = nil;
                g_vid_player_path = nil;
            }
            NSURL *url = [NSURL fileURLWithPath:path];
            AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            BOOL playable = asset.isPlayable;
#pragma clang diagnostic pop
            if (!playable) {
                os_unfair_lock_unlock(&g_vid_audio_lock);
                return 0;
            }
            AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
            g_vid_player = [AVPlayer playerWithPlayerItem:item];
            g_vid_player_path = [path copy];
        }
        AVPlayer *player = g_vid_player;
        os_unfair_lock_unlock(&g_vid_audio_lock);

        if (player) {
            CMTime target = CMTimeMake((int64_t)time_ms, 1000);
            [player seekToTime:target toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
            [player play];
        }
        return 0;
    }
}

int32_t vein_mac_video_audio_pause(void) {
    @autoreleasepool {
        os_unfair_lock_lock(&g_vid_audio_lock);
        AVPlayer *player = g_vid_player;
        os_unfair_lock_unlock(&g_vid_audio_lock);
        if (player) [player pause];
        return 0;
    }
}

int32_t vein_mac_video_audio_stop(void) {
    @autoreleasepool {
        os_unfair_lock_lock(&g_vid_audio_lock);
        AVPlayer *player = g_vid_player;
        g_vid_player = nil;
        g_vid_player_path = nil;
        os_unfair_lock_unlock(&g_vid_audio_lock);
        if (player) [player pause];
        return 0;
    }
}

uint64_t vein_mac_video_audio_time_ms(void) {
    @autoreleasepool {
        os_unfair_lock_lock(&g_vid_audio_lock);
        AVPlayer *player = g_vid_player;
        os_unfair_lock_unlock(&g_vid_audio_lock);
        if (!player) return 0;
        CMTime t = [player currentTime];
        if (!CMTIME_IS_NUMERIC(t)) return 0;
        double sec = CMTimeGetSeconds(t);
        if (sec <= 0.0 || isnan(sec) || isinf(sec)) return 0;
        return (uint64_t)llround(sec * 1000.0);
    }
}

// ============================================================================
// POSIX Symlink Creation
// ============================================================================
int32_t vein_mac_create_symlink(const uint8_t *link_ptr, size_t link_len,
                                const uint8_t *target_ptr, size_t target_len) {
    @autoreleasepool {
        NSString *linkPath = vein_str_from_bytes(link_ptr, link_len);
        NSString *targetPath = vein_str_from_bytes(target_ptr, target_len);
        if (linkPath.length == 0 || targetPath.length == 0) return -1;
        int rc = symlink(targetPath.fileSystemRepresentation, linkPath.fileSystemRepresentation);
        return rc == 0 ? 0 : -1;
    }
}
