#import <Cocoa/Cocoa.h>

typedef NS_ENUM(NSInteger, IslandPage) {
    IslandPageGemini = 0,
    IslandPageSpotify = 1,
    IslandPageFirefox = 2,
    IslandPageClock = 3,
    IslandPageCount = 4
};

@interface BucketData : NSObject
@property (nonatomic, assign) double quotaUsedPct;
@property (nonatomic, assign) double quotaRemainingPct;
@property (nonatomic, assign) double clockElapsedPct;
@property (nonatomic, copy) NSString *timeLeftLabel;
@property (nonatomic, copy) NSString *resetLocalLabel;
@property (nonatomic, assign) BOOL active;
@end

@implementation BucketData
- (instancetype)init {
    if (self = [super init]) {
        _quotaUsedPct = 0.0;
        _quotaRemainingPct = 100.0;
        _clockElapsedPct = 0.0;
        _timeLeftLabel = @"—";
        _resetLocalLabel = @"—";
        _active = NO;
    }
    return self;
}
@end

@interface ContextData : NSObject
@property (nonatomic, assign) NSInteger tokens;
@property (nonatomic, copy) NSString *tokensLabel;
@property (nonatomic, copy) NSString *targetLabel;
@property (nonatomic, assign) double handoverPct;
@property (nonatomic, assign) double windowPct;
@property (nonatomic, assign) double cacheHitPct;
@property (nonatomic, assign) BOOL hasLastTurnBurn;
@property (nonatomic, assign) double lastTurnBurnPct;
@property (nonatomic, copy) NSString *status;
@property (nonatomic, copy) NSString *source;
@property (nonatomic, assign) BOOL active;
@end

@implementation ContextData
- (instancetype)init {
    if (self = [super init]) {
        _tokens = 0;
        _tokensLabel = @"0k";
        _targetLabel = @"350k";
        _handoverPct = 0.0;
        _windowPct = 0.0;
        _cacheHitPct = 0.0;
        _hasLastTurnBurn = NO;
        _lastTurnBurnPct = 0.0;
        _status = @"SHARP";
        _source = @"APP";
        _active = NO;
    }
    return self;
}
@end

@interface SpotifyData : NSObject
@property (nonatomic, assign) BOOL running;
@property (nonatomic, assign) BOOL playing;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@end

@implementation SpotifyData
- (instancetype)init {
    if (self = [super init]) {
        _running = NO;
        _playing = NO;
        _title = @"";
        _artist = @"";
    }
    return self;
}
@end

@protocol HUDCanvasDelegate <NSObject>
- (void)didClickRefresh;
- (void)didClickToggleCollapse;
- (void)didSelectPage:(IslandPage)page;
- (void)didSwipeByDelta:(NSInteger)delta;
- (void)didSpotifyCommand:(NSString *)cmd;
- (void)didLaunchFirefox;
- (void)didOpenClockApp;
@end

@interface HUDCanvasView : NSView
@property (nonatomic, weak) id<HUDCanvasDelegate> delegate;
@property (nonatomic, assign) BOOL ok;
@property (nonatomic, assign) BOOL isRefreshing;
@property (nonatomic, assign) BOOL isCollapsed;
@property (nonatomic, assign) IslandPage currentPage;
@property (nonatomic, copy) NSString *updatedAtLocal;
@property (nonatomic, strong) BucketData *fiveHour;
@property (nonatomic, strong) BucketData *weekly;
@property (nonatomic, strong) ContextData *context;
@property (nonatomic, strong) SpotifyData *spotify;
@property (nonatomic, strong) NSImage *firefoxIcon;
@property (nonatomic, assign) NSRect refreshRect;
@property (nonatomic, assign) NSRect collapseRect;
@property (nonatomic, assign) NSRect spotifyPrevRect;
@property (nonatomic, assign) NSRect spotifyPlayPauseRect;
@property (nonatomic, assign) NSRect spotifyNextRect;
@property (nonatomic, assign) NSRect firefoxLaunchRect;
@property (nonatomic, assign) NSRect clockLaunchRect;
@property (nonatomic, assign) CGFloat swipeAccumX;
@property (nonatomic, assign) BOOL swipeFiredInGesture;
@property (nonatomic, assign) NSTimeInterval lastSwipeTime;
@end

@implementation HUDCanvasView {
    NSRect _pagerDotRects[IslandPageCount];
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (NSColor *)quotaColorForPct:(double)pct warn:(double)warn crit:(double)crit {
    if (pct >= crit) {
        return [NSColor colorWithSRGBRed:0.98 green:0.33 blue:0.33 alpha:1.0];
    } else if (pct >= warn) {
        return [NSColor colorWithSRGBRed:0.98 green:0.69 blue:0.19 alpha:1.0];
    }
    return [NSColor colorWithSRGBRed:0.18 green:0.85 blue:0.56 alpha:1.0];
}

- (NSColor *)clockColor {
    return [NSColor colorWithSRGBRed:0.34 green:0.68 blue:0.98 alpha:1.0];
}

- (NSColor *)cacheColorForPct:(double)pct {
    if (pct >= 50.0) {
        return [NSColor colorWithSRGBRed:0.22 green:0.82 blue:0.78 alpha:1.0];
    }
    return [NSColor colorWithSRGBRed:0.60 green:0.52 blue:0.98 alpha:1.0];
}

- (NSColor *)spotifyGreen {
    return [NSColor colorWithSRGBRed:0.118 green:0.843 blue:0.376 alpha:1.0];
}

- (NSColor *)firefoxOrange {
    return [NSColor colorWithSRGBRed:1.0 green:0.443 blue:0.224 alpha:1.0];
}

- (NSColor *)clockAccent {
    return [NSColor colorWithSRGBRed:0.38 green:0.78 blue:1.0 alpha:1.0];
}

- (NSColor *)paceColor {
    if (self.context.handoverPct >= 95.0 || self.fiveHour.quotaUsedPct >= 85.0) {
        return [NSColor colorWithSRGBRed:0.98 green:0.33 blue:0.33 alpha:1.0];
    }
    double diff = self.fiveHour.quotaUsedPct - self.fiveHour.clockElapsedPct;
    if (self.context.handoverPct >= 63.0 || diff > 15.0) {
        return [NSColor colorWithSRGBRed:0.98 green:0.70 blue:0.20 alpha:1.0];
    }
    return [NSColor colorWithSRGBRed:0.18 green:0.85 blue:0.56 alpha:1.0];
}

- (NSColor *)activeAccentColor {
    switch (self.currentPage) {
        case IslandPageSpotify: return [self spotifyGreen];
        case IslandPageFirefox: return [self firefoxOrange];
        case IslandPageClock: return [self clockAccent];
        default: return [self paceColor];
    }
}

#pragma mark - 7-Segment Retro Digital Clock

- (void)drawSevenSegBarFrom:(NSPoint)p1 to:(NSPoint)p2 thickness:(CGFloat)t color:(NSColor *)color {
    [color setFill];
    NSBezierPath *path = [NSBezierPath bezierPath];
    CGFloat half = t / 2.0;
    if (fabs(p2.x - p1.x) > fabs(p2.y - p1.y)) {
        // Horizontal tapered LCD segment
        CGFloat x0 = fmin(p1.x, p2.x);
        CGFloat x1 = fmax(p1.x, p2.x);
        CGFloat y = p1.y;
        [path moveToPoint:NSMakePoint(x0, y)];
        [path lineToPoint:NSMakePoint(x0 + half, y - half)];
        [path lineToPoint:NSMakePoint(x1 - half, y - half)];
        [path lineToPoint:NSMakePoint(x1, y)];
        [path lineToPoint:NSMakePoint(x1 - half, y + half)];
        [path lineToPoint:NSMakePoint(x0 + half, y + half)];
    } else {
        // Vertical tapered LCD segment
        CGFloat y0 = fmin(p1.y, p2.y);
        CGFloat y1 = fmax(p1.y, p2.y);
        CGFloat x = p1.x;
        [path moveToPoint:NSMakePoint(x, y0)];
        [path lineToPoint:NSMakePoint(x + half, y0 + half)];
        [path lineToPoint:NSMakePoint(x + half, y1 - half)];
        [path lineToPoint:NSMakePoint(x, y1)];
        [path lineToPoint:NSMakePoint(x - half, y1 - half)];
        [path lineToPoint:NSMakePoint(x - half, y0 + half)];
    }
    [path closePath];
    [path fill];
}

- (void)drawSevenSegmentDigit:(NSInteger)digit inRect:(NSRect)r onColor:(NSColor *)onColor offColor:(NSColor *)offColor {
    // Bitmask: a(top)=0, b(tr)=1, c(br)=2, d(bot)=3, e(bl)=4, f(tl)=5, g(mid)=6
    static const int masks[10] = {
        0x3F, // 0
        0x06, // 1
        0x5B, // 2
        0x4F, // 3
        0x66, // 4
        0x6D, // 5
        0x7D, // 6
        0x07, // 7
        0x7F, // 8
        0x6F  // 9
    };
    int mask = (digit >= 0 && digit <= 9) ? masks[digit] : 0;
    CGFloat x0 = NSMinX(r);
    CGFloat x1 = NSMaxX(r);
    CGFloat y0 = NSMinY(r);
    CGFloat ym = NSMidY(r);
    CGFloat y1 = NSMaxY(r);
    CGFloat t = fmax(2.0, r.size.width * 0.17);
    CGFloat gap = t * 0.35;

    [self drawSevenSegBarFrom:NSMakePoint(x0 + gap, y0) to:NSMakePoint(x1 - gap, y0) thickness:t color:((mask & 0x01) ? onColor : offColor)]; // a
    [self drawSevenSegBarFrom:NSMakePoint(x1, y0 + gap) to:NSMakePoint(x1, ym - gap) thickness:t color:((mask & 0x02) ? onColor : offColor)]; // b
    [self drawSevenSegBarFrom:NSMakePoint(x1, ym + gap) to:NSMakePoint(x1, y1 - gap) thickness:t color:((mask & 0x04) ? onColor : offColor)]; // c
    [self drawSevenSegBarFrom:NSMakePoint(x0 + gap, y1) to:NSMakePoint(x1 - gap, y1) thickness:t color:((mask & 0x08) ? onColor : offColor)]; // d
    [self drawSevenSegBarFrom:NSMakePoint(x0, ym + gap) to:NSMakePoint(x0, y1 - gap) thickness:t color:((mask & 0x10) ? onColor : offColor)]; // e
    [self drawSevenSegBarFrom:NSMakePoint(x0, y0 + gap) to:NSMakePoint(x0, ym - gap) thickness:t color:((mask & 0x20) ? onColor : offColor)]; // f
    [self drawSevenSegBarFrom:NSMakePoint(x0 + gap, ym) to:NSMakePoint(x1 - gap, ym) thickness:t color:((mask & 0x40) ? onColor : offColor)]; // g
}

- (void)drawClockTimeInRect:(NSRect)bezelRect showSeconds:(BOOL)showSeconds {
    NSDate *now = [NSDate date];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *comps = [cal components:(NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond) fromDate:now];
    NSInteger hr24 = comps.hour;
    NSInteger hr12 = hr24 % 12;
    if (hr12 == 0) hr12 = 12;
    NSInteger mn = comps.minute;
    NSInteger sc = comps.second;
    BOOL colonOn = (sc % 2 == 0);

    NSColor *onColor = [NSColor colorWithWhite:0.97 alpha:0.98];
    NSColor *offColor = [NSColor colorWithWhite:1.0 alpha:0.06];
    NSColor *accent = [self clockAccent];

    CGFloat padX = showSeconds ? 16.0 : 12.0;
    CGFloat padY = showSeconds ? 11.0 : 7.0;
    CGFloat innerW = bezelRect.size.width - padX * 2.0;
    CGFloat innerH = bezelRect.size.height - padY * 2.0;
    CGFloat y0 = bezelRect.origin.y + padY;

    if (!showSeconds) {
        // 4 large digits HH:MM
        CGFloat dW = (innerW - 18.0) / 4.0;
        CGFloat colonW = 6.0;
        CGFloat gap = 4.0;
        CGFloat totalW = 4 * dW + 2 * gap + colonW + 2 * gap;
        CGFloat x = bezelRect.origin.x + (bezelRect.size.width - totalW) / 2.0;

        NSInteger digits[4] = { hr12 / 10, hr12 % 10, mn / 10, mn % 10 };
        for (int i = 0; i < 4; i++) {
            NSRect dr = NSMakeRect(x, y0, dW, innerH);
            if (i == 0 && digits[0] == 0) {
                [self drawSevenSegmentDigit:digits[i] inRect:dr onColor:offColor offColor:offColor];
            } else {
                [self drawSevenSegmentDigit:digits[i] inRect:dr onColor:onColor offColor:offColor];
            }
            x += dW;
            if (i == 1) {
                CGFloat dotS = fmax(2.6, dW * 0.22);
                NSColor *cc = colonOn ? accent : offColor;
                [cc setFill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x + gap + (colonW - dotS)/2.0, y0 + innerH*0.27, dotS, dotS) xRadius:0.8 yRadius:0.8] fill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x + gap + (colonW - dotS)/2.0, y0 + innerH*0.63, dotS, dotS) xRadius:0.8 yRadius:0.8] fill];
                x += gap + colonW + gap;
            } else if (i < 3) {
                x += gap;
            }
        }
    } else {
        // 4 large digits HH:MM + 2 smaller seconds digits
        CGFloat dH = innerH;
        CGFloat dW = 24.0;
        CGFloat sH = dH * 0.62;
        CGFloat sW = 14.0;
        CGFloat gap = 6.0;
        CGFloat colonW = 7.0;
        CGFloat totalW = 4*dW + 2*gap + (gap + colonW + gap) + 10.0 + 2*sW + 4.0;
        CGFloat x = bezelRect.origin.x + (bezelRect.size.width - totalW) / 2.0 - 2.0;

        NSInteger digits[4] = { hr12 / 10, hr12 % 10, mn / 10, mn % 10 };
        for (int i = 0; i < 4; i++) {
            NSRect dr = NSMakeRect(x, y0, dW, dH);
            if (i == 0 && digits[0] == 0) {
                [self drawSevenSegmentDigit:digits[i] inRect:dr onColor:offColor offColor:offColor];
            } else {
                [self drawSevenSegmentDigit:digits[i] inRect:dr onColor:onColor offColor:offColor];
            }
            x += dW;
            if (i == 1) {
                CGFloat dotS = 4.0;
                NSColor *cc = colonOn ? accent : offColor;
                [cc setFill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x + gap + (colonW - dotS)/2.0, y0 + dH*0.26, dotS, dotS) xRadius:1.0 yRadius:1.0] fill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x + gap + (colonW - dotS)/2.0, y0 + dH*0.64, dotS, dotS) xRadius:1.0 yRadius:1.0] fill];
                x += gap + colonW + gap;
            } else if (i < 3) {
                x += gap;
            }
        }
        x += 10.0;
        CGFloat sy = y0 + (dH - sH);
        [self drawSevenSegmentDigit:sc / 10 inRect:NSMakeRect(x, sy, sW, sH) onColor:accent offColor:offColor];
        [self drawSevenSegmentDigit:sc % 10 inRect:NSMakeRect(x + sW + 4.0, sy, sW, sH) onColor:accent offColor:offColor];
    }
}

#pragma mark - Shared Icons & Chrome

- (void)drawSpotifyLogoInRect:(NSRect)rect alpha:(CGFloat)alpha {
    [NSGraphicsContext saveGraphicsState];

    NSColor *green = [[self spotifyGreen] colorWithAlphaComponent:alpha];
    NSColor *barColor = [NSColor colorWithSRGBRed:0.062 green:0.072 blue:0.102 alpha:0.98];

    [green setFill];
    [[NSBezierPath bezierPathWithOvalInRect:rect] fill];

    NSAffineTransform *tx = [NSAffineTransform transform];
    [tx translateXBy:NSMidX(rect) yBy:NSMidY(rect)];
    [tx rotateByDegrees:-8.0];
    [tx scaleBy:rect.size.width / 100.0];
    [tx concat];

    [barColor setStroke];

    NSBezierPath *arc1 = [NSBezierPath bezierPath];
    [arc1 setLineWidth:9.0];
    [arc1 setLineCapStyle:NSLineCapStyleRound];
    [arc1 moveToPoint:NSMakePoint(-28.0, -14.0)];
    [arc1 curveToPoint:NSMakePoint(28.0, -14.0)
         controlPoint1:NSMakePoint(-10.0, -23.0)
         controlPoint2:NSMakePoint(10.0, -23.0)];
    [arc1 stroke];

    NSBezierPath *arc2 = [NSBezierPath bezierPath];
    [arc2 setLineWidth:7.8];
    [arc2 setLineCapStyle:NSLineCapStyleRound];
    [arc2 moveToPoint:NSMakePoint(-24.0, 2.0)];
    [arc2 curveToPoint:NSMakePoint(24.0, 2.0)
         controlPoint1:NSMakePoint(-8.0, -6.0)
         controlPoint2:NSMakePoint(8.0, -6.0)];
    [arc2 stroke];

    NSBezierPath *arc3 = [NSBezierPath bezierPath];
    [arc3 setLineWidth:6.6];
    [arc3 setLineCapStyle:NSLineCapStyleRound];
    [arc3 moveToPoint:NSMakePoint(-19.5, 17.5)];
    [arc3 curveToPoint:NSMakePoint(19.5, 17.5)
         controlPoint1:NSMakePoint(-6.5, 11.0)
         controlPoint2:NSMakePoint(6.5, 11.0)];
    [arc3 stroke];

    [NSGraphicsContext restoreGraphicsState];
}

- (void)drawPrevIconInRect:(NSRect)r color:(NSColor *)color {
    [color setFill];
    CGFloat barW = 2.0;
    CGFloat h = 10.0;
    CGFloat cy = NSMidY(r);
    CGFloat x0 = NSMidX(r) - 6.0;
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x0, cy - h / 2.0, barW, h) xRadius:0.8 yRadius:0.8] fill];

    NSBezierPath *tri = [NSBezierPath bezierPath];
    [tri moveToPoint:NSMakePoint(x0 + 2.5, cy)];
    [tri lineToPoint:NSMakePoint(x0 + 11.0, cy - h / 2.0)];
    [tri lineToPoint:NSMakePoint(x0 + 11.0, cy + h / 2.0)];
    [tri closePath];
    [tri fill];
}

- (void)drawNextIconInRect:(NSRect)r color:(NSColor *)color {
    [color setFill];
    CGFloat barW = 2.0;
    CGFloat h = 10.0;
    CGFloat cy = NSMidY(r);
    CGFloat xEnd = NSMidX(r) + 6.0;
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(xEnd - barW, cy - h / 2.0, barW, h) xRadius:0.8 yRadius:0.8] fill];

    NSBezierPath *tri = [NSBezierPath bezierPath];
    [tri moveToPoint:NSMakePoint(xEnd - 2.5, cy)];
    [tri lineToPoint:NSMakePoint(xEnd - 11.0, cy - h / 2.0)];
    [tri lineToPoint:NSMakePoint(xEnd - 11.0, cy + h / 2.0)];
    [tri closePath];
    [tri fill];
}

- (void)drawPlayPauseIconInRect:(NSRect)r playing:(BOOL)playing color:(NSColor *)color {
    [color setFill];
    CGFloat cx = NSMidX(r);
    CGFloat cy = NSMidY(r);
    if (playing) {
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(cx - 4.5, cy - 5.5, 3.0, 11.0) xRadius:1.0 yRadius:1.0] fill];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(cx + 1.5, cy - 5.5, 3.0, 11.0) xRadius:1.0 yRadius:1.0] fill];
    } else {
        NSBezierPath *tri = [NSBezierPath bezierPath];
        [tri moveToPoint:NSMakePoint(cx - 3.5, cy - 5.8)];
        [tri lineToPoint:NSMakePoint(cx + 6.0, cy)];
        [tri lineToPoint:NSMakePoint(cx - 3.5, cy + 5.8)];
        [tri closePath];
        [tri fill];
    }
}

- (void)drawPagerDotsAtY:(CGFloat)y {
    CGFloat w = self.bounds.size.width;
    CGFloat dotH = 5.0;
    CGFloat activeW = 12.0;
    CGFloat idleW = 5.0;
    CGFloat gap = 5.0;
    CGFloat totalW = activeW + (IslandPageCount - 1) * idleW + (IslandPageCount - 1) * gap;
    CGFloat x = (w - totalW) / 2.0;

    for (NSInteger i = 0; i < IslandPageCount; i++) {
        BOOL active = (i == self.currentPage);
        CGFloat dw = active ? activeW : idleW;
        NSRect dr = NSMakeRect(x, y, dw, dotH);
        // Generous clickable hit box around each pager dot
        _pagerDotRects[i] = NSInsetRect(dr, -3.0, -5.0);

        NSColor *c = active ? [self activeAccentColor] : [NSColor colorWithWhite:1.0 alpha:0.26];
        [c setFill];
        [[NSBezierPath bezierPathWithRoundedRect:dr xRadius:2.5 yRadius:2.5] fill];
        x += dw + gap;
    }
}

#pragma mark - Gemini Drawing Helpers

- (void)drawHorizontalBarAtX:(CGFloat)x
                           y:(CGFloat)y
                       width:(CGFloat)w
                       label:(NSString *)label
                   rightText:(NSString *)rightText
                     percent:(double)pct
                       color:(NSColor *)fillColor {
    NSMutableParagraphStyle *truncStyle = [[NSMutableParagraphStyle alloc] init];
    truncStyle.lineBreakMode = NSLineBreakByTruncatingTail;

    NSDictionary *labelAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:10.0 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.74],
        NSParagraphStyleAttributeName: truncStyle
    };
    NSDictionary *valAttrs = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:10.0 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.93]
    };

    NSSize valSize = [rightText sizeWithAttributes:valAttrs];
    CGFloat maxLabelW = fmax(40.0, w - valSize.width - 8.0);
    [label drawInRect:NSMakeRect(x, y, maxLabelW, 14.0) withAttributes:labelAttrs];
    [rightText drawAtPoint:NSMakePoint(x + w - valSize.width, y) withAttributes:valAttrs];

    CGFloat barY = y + 15.5;
    CGFloat barH = 6.0;
    NSRect trackRect = NSMakeRect(x, barY, w, barH);
    [[NSColor colorWithWhite:1.0 alpha:0.11] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:trackRect xRadius:3.0 yRadius:3.0] fill];

    double clamped = fmax(0.0, fmin(100.0, pct));
    if (clamped > 0.0) {
        CGFloat fillW = fmin(w, fmax(5.0, w * (clamped / 100.0)));
        NSRect fillRect = NSMakeRect(x, barY, fillW, barH);
        [fillColor setFill];
        [[NSBezierPath bezierPathWithRoundedRect:fillRect xRadius:3.0 yRadius:3.0] fill];
    }
}

- (void)drawWindowCardAtY:(CGFloat)y
                    title:(NSString *)title
                 subtitle:(NSString *)subtitle
                   bucket:(BucketData *)bucket {
    CGFloat cardX = 11.0;
    CGFloat cardW = self.bounds.size.width - 22.0;
    CGFloat cardH = 84.0;

    NSRect cardRect = NSMakeRect(cardX, y, cardW, cardH);
    [[NSColor colorWithWhite:1.0 alpha:0.048] setFill];
    NSBezierPath *cardPath = [NSBezierPath bezierPathWithRoundedRect:cardRect xRadius:9.5 yRadius:9.5];
    [cardPath fill];
    [[NSColor colorWithWhite:1.0 alpha:0.06] setStroke];
    [cardPath setLineWidth:1.0];
    [cardPath stroke];

    NSDictionary *titleAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:10.5 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.93],
        NSKernAttributeName: @(0.3)
    };
    NSDictionary *subAttrs = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:9.5 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.56]
    };

    [title drawAtPoint:NSMakePoint(cardX + 10.0, y + 7.5) withAttributes:titleAttrs];
    NSSize subSize = [subtitle sizeWithAttributes:subAttrs];
    [subtitle drawAtPoint:NSMakePoint(cardX + cardW - 10.0 - subSize.width, y + 8.0) withAttributes:subAttrs];

    NSString *qRight = [NSString stringWithFormat:@"%.0f%%", bucket.quotaUsedPct];
    [self drawHorizontalBarAtX:cardX + 10.0
                             y:y + 26.5
                         width:cardW - 20.0
                         label:@"Quota Used"
                     rightText:qRight
                       percent:bucket.quotaUsedPct
                         color:[self quotaColorForPct:bucket.quotaUsedPct warn:60.0 crit:85.0]];

    NSString *cLabel = [NSString stringWithFormat:@"Clock (%@ left)", bucket.timeLeftLabel ?: @"—"];
    NSString *cRight = [NSString stringWithFormat:@"%.0f%%", bucket.clockElapsedPct];
    [self drawHorizontalBarAtX:cardX + 10.0
                             y:y + 54.0
                         width:cardW - 20.0
                         label:cLabel
                     rightText:cRight
                       percent:bucket.clockElapsedPct
                         color:[self clockColor]];
}

- (void)drawContextCardAtY:(CGFloat)y {
    CGFloat cardX = 11.0;
    CGFloat cardW = self.bounds.size.width - 22.0;
    CGFloat cardH = 84.0;

    NSColor *ctxColor = [self quotaColorForPct:self.context.handoverPct warn:63.0 crit:95.0];

    NSRect cardRect = NSMakeRect(cardX, y, cardW, cardH);
    [[NSColor colorWithWhite:1.0 alpha:0.048] setFill];
    NSBezierPath *cardPath = [NSBezierPath bezierPathWithRoundedRect:cardRect xRadius:9.5 yRadius:9.5];
    [cardPath fill];

    if (self.context.handoverPct >= 95.0) {
        [[ctxColor colorWithAlphaComponent:0.48] setStroke];
    } else {
        [[NSColor colorWithWhite:1.0 alpha:0.06] setStroke];
    }
    [cardPath setLineWidth:1.0];
    [cardPath stroke];

    NSDictionary *titleAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:10.5 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.93],
        NSKernAttributeName: @(0.3)
    };
    NSDictionary *badgeAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:8.5 weight:NSFontWeightHeavy],
        NSForegroundColorAttributeName: ctxColor,
        NSKernAttributeName: @(0.35)
    };

    NSString *src = self.context.source.length > 0 ? self.context.source : @"APP";
    NSString *cardTitle = [NSString stringWithFormat:@"CONTEXT · %@", src];
    [cardTitle drawAtPoint:NSMakePoint(cardX + 10.0, y + 7.5) withAttributes:titleAttrs];

    NSString *badge = self.context.status ?: @"SHARP";
    NSSize bSize = [badge sizeWithAttributes:badgeAttrs];
    CGFloat pillPadX = 6.0;
    CGFloat pillH = 14.5;
    CGFloat pillW = bSize.width + (pillPadX * 2.0);
    CGFloat pillX = cardX + cardW - 10.0 - pillW;
    CGFloat pillY = y + 6.5;
    NSRect pillRect = NSMakeRect(pillX, pillY, pillW, pillH);
    [[ctxColor colorWithAlphaComponent:0.15] setFill];
    NSBezierPath *pillPath = [NSBezierPath bezierPathWithRoundedRect:pillRect xRadius:4.5 yRadius:4.5];
    [pillPath fill];
    [[ctxColor colorWithAlphaComponent:0.35] setStroke];
    [pillPath setLineWidth:0.75];
    [pillPath stroke];
    [badge drawAtPoint:NSMakePoint(pillX + pillPadX, pillY + 2.0) withAttributes:badgeAttrs];

    NSString *hLabel = [NSString stringWithFormat:@"Session (%@/%@ · %.1f%% 1M)",
                        self.context.tokensLabel ?: @"0k",
                        self.context.targetLabel ?: @"350k",
                        self.context.windowPct];
    NSString *hRight = [NSString stringWithFormat:@"%.0f%%", self.context.handoverPct];
    [self drawHorizontalBarAtX:cardX + 10.0
                             y:y + 26.5
                         width:cardW - 20.0
                         label:hLabel
                     rightText:hRight
                       percent:self.context.handoverPct
                         color:ctxColor];

    NSString *cLabel = self.context.hasLastTurnBurn
        ? [NSString stringWithFormat:@"Prefix Cache · Δ%.2f%% 5h", self.context.lastTurnBurnPct]
        : @"Prefix Cache Hit";
    NSString *cRight = [NSString stringWithFormat:@"%.0f%%", self.context.cacheHitPct];
    [self drawHorizontalBarAtX:cardX + 10.0
                             y:y + 54.0
                         width:cardW - 20.0
                         label:cLabel
                     rightText:cRight
                       percent:self.context.cacheHitPct
                         color:[self cacheColorForPct:self.context.cacheHitPct]];
}

- (void)drawVerticalTubeAtY:(CGFloat)y
                      title:(NSString *)title
                 primaryPct:(double)pPct
               secondaryPct:(double)sPct
               primaryColor:(NSColor *)pColor
             secondaryColor:(NSColor *)sColor
                bottomLabel:(NSString *)bLabel {
    CGFloat w = self.bounds.size.width;
    NSDictionary *titleAttrs = @{
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:8.5 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.85]
    };
    NSSize tSize = [title sizeWithAttributes:titleAttrs];
    [title drawAtPoint:NSMakePoint((w - tSize.width) / 2.0, y) withAttributes:titleAttrs];

    CGFloat tubeTop = y + 14.0;
    CGFloat tubeH = 42.0;
    CGFloat qX = (w / 2.0) - 6.0;
    CGFloat cX = (w / 2.0) + 2.0;

    NSRect qTrack = NSMakeRect(qX, tubeTop, 5.0, tubeH);
    [[NSColor colorWithWhite:1.0 alpha:0.12] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:qTrack xRadius:2.5 yRadius:2.5] fill];

    double qClamped = fmax(0.0, fmin(100.0, pPct));
    if (qClamped > 0.0) {
        CGFloat fh = fmax(3.0, tubeH * (qClamped / 100.0));
        NSRect qFill = NSMakeRect(qX, tubeTop + tubeH - fh, 5.0, fh);
        [pColor setFill];
        [[NSBezierPath bezierPathWithRoundedRect:qFill xRadius:2.5 yRadius:2.5] fill];
    }

    NSRect cTrack = NSMakeRect(cX, tubeTop, 4.0, tubeH);
    [[NSColor colorWithWhite:1.0 alpha:0.12] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:cTrack xRadius:2.0 yRadius:2.0] fill];

    double cClamped = fmax(0.0, fmin(100.0, sPct));
    if (cClamped > 0.0) {
        CGFloat ch = fmax(3.0, tubeH * (cClamped / 100.0));
        NSRect cFill = NSMakeRect(cX, tubeTop + tubeH - ch, 4.0, ch);
        [sColor setFill];
        [[NSBezierPath bezierPathWithRoundedRect:cFill xRadius:2.0 yRadius:2.0] fill];
    }

    NSDictionary *pctAttrs = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:8.0 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: pColor
    };
    NSSize pSize = [bLabel sizeWithAttributes:pctAttrs];
    [bLabel drawAtPoint:NSMakePoint((w - pSize.width) / 2.0, tubeTop + tubeH + 3.0) withAttributes:pctAttrs];
}

- (void)drawDividerAtY:(CGFloat)y {
    NSBezierPath *div = [NSBezierPath bezierPath];
    [div moveToPoint:NSMakePoint(10.0, y)];
    [div lineToPoint:NSMakePoint(self.bounds.size.width - 10.0, y)];
    [[NSColor colorWithWhite:1.0 alpha:0.14] setStroke];
    [div stroke];
}

#pragma mark - Page Renderers

- (void)resetHitRects {
    self.refreshRect = NSZeroRect;
    self.collapseRect = NSZeroRect;
    self.spotifyPrevRect = NSZeroRect;
    self.spotifyPlayPauseRect = NSZeroRect;
    self.spotifyNextRect = NSZeroRect;
    self.firefoxLaunchRect = NSZeroRect;
    self.clockLaunchRect = NSZeroRect;
    for (NSInteger i = 0; i < IslandPageCount; i++) {
        _pagerDotRects[i] = NSZeroRect;
    }
}

- (void)drawCollapsed {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    if (self.currentPage == IslandPageClock) {
        // Wide sideways retro bedside clock pill
        self.collapseRect = NSMakeRect(w - 22.0, 2.0, 18.0, 18.0);
        NSDictionary *btnAttrs = @{
            NSFontAttributeName: [NSFont systemFontOfSize:11.0 weight:NSFontWeightBold],
            NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.65]
        };
        [@"‹" drawAtPoint:NSMakePoint(w - 15.0, 3.0) withAttributes:btnAttrs];

        // Inner double-bezel retro screen
        NSRect bezel = NSMakeRect(8.0, 9.0, w - 26.0, 36.0);
        self.clockLaunchRect = bezel;
        NSBezierPath *bezelPath = [NSBezierPath bezierPathWithRoundedRect:bezel xRadius:7.0 yRadius:7.0];
        [[NSColor colorWithWhite:1.0 alpha:0.05] setFill];
        [bezelPath fill];
        [[[self clockAccent] colorWithAlphaComponent:0.30] setStroke];
        [bezelPath setLineWidth:1.0];
        [bezelPath stroke];

        [self drawClockTimeInRect:bezel showSeconds:NO];
        [self drawPagerDotsAtY:h - 12.0];
        return;
    }

    self.collapseRect = NSMakeRect(4.0, 4.0, w - 8.0, 22.0);
    NSDictionary *btnAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:13.0 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.85]
    };
    NSString *chevron = @"‹";
    NSSize cs = [chevron sizeWithAttributes:btnAttrs];
    [chevron drawAtPoint:NSMakePoint((w - cs.width) / 2.0, 5.0) withAttributes:btnAttrs];

    if (self.currentPage == IslandPageGemini) {
        [self drawVerticalTubeAtY:28.0
                            title:@"5H"
                       primaryPct:self.fiveHour.quotaUsedPct
                     secondaryPct:self.fiveHour.clockElapsedPct
                     primaryColor:[self quotaColorForPct:self.fiveHour.quotaUsedPct warn:60.0 crit:85.0]
                   secondaryColor:[self clockColor]
                      bottomLabel:[NSString stringWithFormat:@"%.0f%%", self.fiveHour.quotaUsedPct]];

        [self drawDividerAtY:106.0];

        [self drawVerticalTubeAtY:113.0
                            title:@"WK"
                       primaryPct:self.weekly.quotaUsedPct
                     secondaryPct:self.weekly.clockElapsedPct
                     primaryColor:[self quotaColorForPct:self.weekly.quotaUsedPct warn:60.0 crit:85.0]
                   secondaryColor:[self clockColor]
                      bottomLabel:[NSString stringWithFormat:@"%.0f%%", self.weekly.quotaUsedPct]];

        [self drawDividerAtY:191.0];

        [self drawVerticalTubeAtY:198.0
                            title:@"CTX"
                       primaryPct:self.context.handoverPct
                     secondaryPct:self.context.cacheHitPct
                     primaryColor:[self quotaColorForPct:self.context.handoverPct warn:63.0 crit:95.0]
                   secondaryColor:[self cacheColorForPct:self.context.cacheHitPct]
                      bottomLabel:self.context.tokensLabel ?: @"0k"];
    } else if (self.currentPage == IslandPageSpotify) {
        CGFloat iconSize = 28.0;
        NSRect iconRect = NSMakeRect((w - iconSize) / 2.0, 34.0, iconSize, iconSize);
        [self drawSpotifyLogoInRect:iconRect alpha:(self.spotify.playing ? 1.0 : 0.80)];
        self.spotifyPlayPauseRect = NSInsetRect(iconRect, -4.0, -4.0);
    } else if (self.currentPage == IslandPageFirefox) {
        CGFloat iconSize = 30.0;
        NSRect iconRect = NSMakeRect((w - iconSize) / 2.0, 33.0, iconSize, iconSize);
        if (self.firefoxIcon) {
            [self.firefoxIcon drawInRect:iconRect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
        }
        self.firefoxLaunchRect = NSInsetRect(iconRect, -4.0, -4.0);
    }

    [self drawPagerDotsAtY:h - 14.0];
}

- (void)drawExpandedGemini {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    NSRect dotRect = NSMakeRect(13.0, 14.5, 7.0, 7.0);
    [[self paceColor] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:dotRect] fill];

    NSDictionary *headerAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:11.0 weight:NSFontWeightHeavy],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.95],
        NSKernAttributeName: @(0.45)
    };
    [@"GEMINI TRACKER" drawAtPoint:NSMakePoint(26.0, 10.5) withAttributes:headerAttrs];

    self.refreshRect = NSMakeRect(w - 48.0, 8.0, 18.0, 20.0);
    self.collapseRect = NSMakeRect(w - 27.0, 8.0, 18.0, 20.0);

    NSDictionary *iconAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:12.0 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.75]
    };
    NSString *refIcon = self.isRefreshing ? @"…" : @"↻";
    [refIcon drawAtPoint:NSMakePoint(w - 44.0, 10.0) withAttributes:iconAttrs];
    [@"›" drawAtPoint:NSMakePoint(w - 22.0, 9.5) withAttributes:iconAttrs];

    NSString *fhSub = self.fiveHour.active
        ? [NSString stringWithFormat:@"↻ %@", self.fiveHour.resetLocalLabel]
        : @"Idle";
    [self drawWindowCardAtY:34.0 title:@"5-HOUR WINDOW" subtitle:fhSub bucket:self.fiveHour];

    NSString *wkSub = self.weekly.active
        ? [NSString stringWithFormat:@"↻ %@", self.weekly.timeLeftLabel]
        : @"Idle";
    [self drawWindowCardAtY:124.0 title:@"WEEKLY WINDOW" subtitle:wkSub bucket:self.weekly];

    [self drawContextCardAtY:214.0];

    NSDictionary *footLeftAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:9.0 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.46]
    };
    NSString *footLeft = [NSString stringWithFormat:@"Synced %@", self.updatedAtLocal ?: @"—"];
    [footLeft drawAtPoint:NSMakePoint(13.0, 308.0) withAttributes:footLeftAttrs];

    NSString *src = self.context.source.length > 0 ? self.context.source : @"APP";
    NSString *footRight = [NSString stringWithFormat:@"%.0f%% 5h used · %@ %@",
                           self.fiveHour.quotaUsedPct,
                           self.context.tokensLabel ?: @"0k",
                           src];
    NSDictionary *footRightAttrs = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:9.0 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: [self paceColor]
    };
    NSSize frSize = [footRight sizeWithAttributes:footRightAttrs];
    [footRight drawAtPoint:NSMakePoint(w - 13.0 - frSize.width, 308.0) withAttributes:footRightAttrs];

    [self drawPagerDotsAtY:h - 15.0];
}

- (void)drawExpandedSpotify {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    NSColor *green = [self spotifyGreen];

    [self drawSpotifyLogoInRect:NSMakeRect(13.0, 10.0, 16.0, 16.0) alpha:1.0];

    NSString *statusText = !self.spotify.running ? @"SPOTIFY IDLE" : (self.spotify.playing ? @"NOW PLAYING" : @"PAUSED");
    NSColor *statusColor = self.spotify.playing ? green : [NSColor colorWithWhite:1.0 alpha:0.55];
    NSDictionary *statusAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:9.5 weight:NSFontWeightHeavy],
        NSForegroundColorAttributeName: statusColor,
        NSKernAttributeName: @(0.5)
    };
    [statusText drawAtPoint:NSMakePoint(34.0, 11.5) withAttributes:statusAttrs];

    self.collapseRect = NSMakeRect(w - 28.0, 6.0, 22.0, 22.0);
    NSDictionary *chevAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:13.0 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.75]
    };
    [@"›" drawAtPoint:NSMakePoint(w - 21.0, 7.5) withAttributes:chevAttrs];

    NSMutableParagraphStyle *truncStyle = [[NSMutableParagraphStyle alloc] init];
    truncStyle.lineBreakMode = NSLineBreakByTruncatingTail;

    NSString *displayTitle = self.spotify.title.length > 0
        ? self.spotify.title
        : (self.spotify.running ? @"Nothing playing" : @"Open Spotify to play");
    NSString *displayArtist = self.spotify.artist.length > 0
        ? self.spotify.artist
        : (self.spotify.running ? @"Start a playlist in Spotify" : @"Updates automatically when playing");

    NSDictionary *titleAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:13.0 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.96],
        NSParagraphStyleAttributeName: truncStyle
    };
    NSDictionary *artistAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.60],
        NSParagraphStyleAttributeName: truncStyle
    };

    [displayTitle drawInRect:NSMakeRect(13.0, 33.0, w - 26.0, 18.0) withAttributes:titleAttrs];
    [displayArtist drawInRect:NSMakeRect(13.0, 51.0, w - 26.0, 15.0) withAttributes:artistAttrs];

    NSBezierPath *div = [NSBezierPath bezierPath];
    [div moveToPoint:NSMakePoint(12.0, 70.0)];
    [div lineToPoint:NSMakePoint(w - 12.0, 70.0)];
    [[NSColor colorWithWhite:1.0 alpha:0.10] setStroke];
    [div stroke];

    CGFloat btnY = 75.5;
    CGFloat btnH = 26.0;
    CGFloat cx = w / 2.0;

    self.spotifyPrevRect = NSMakeRect(cx - 66.0, btnY, 36.0, btnH);
    self.spotifyPlayPauseRect = NSMakeRect(cx - 18.0, btnY, 36.0, btnH);
    self.spotifyNextRect = NSMakeRect(cx + 30.0, btnY, 36.0, btnH);

    NSRect ppCircle = NSMakeRect(cx - 14.0, btnY + 0.5, 28.0, 25.0);
    if (self.spotify.playing) {
        [[green colorWithAlphaComponent:0.95] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:ppCircle xRadius:12.5 yRadius:12.5] fill];
        [self drawPlayPauseIconInRect:self.spotifyPlayPauseRect playing:YES color:[NSColor colorWithSRGBRed:0.05 green:0.06 blue:0.08 alpha:1.0]];
    } else {
        [[NSColor colorWithWhite:1.0 alpha:0.14] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:ppCircle xRadius:12.5 yRadius:12.5] fill];
        [self drawPlayPauseIconInRect:self.spotifyPlayPauseRect playing:NO color:[NSColor colorWithWhite:1.0 alpha:0.95]];
    }

    NSColor *sideBtnColor = [NSColor colorWithWhite:1.0 alpha:0.86];
    [self drawPrevIconInRect:self.spotifyPrevRect color:sideBtnColor];
    [self drawNextIconInRect:self.spotifyNextRect color:sideBtnColor];

    [self drawPagerDotsAtY:h - 14.0];
}

- (void)drawExpandedFirefox {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    NSDictionary *headerAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:9.5 weight:NSFontWeightHeavy],
        NSForegroundColorAttributeName: [self firefoxOrange],
        NSKernAttributeName: @(0.5)
    };
    [@"QUICK LAUNCH" drawAtPoint:NSMakePoint(14.0, 11.5) withAttributes:headerAttrs];

    self.collapseRect = NSMakeRect(w - 28.0, 6.0, 22.0, 22.0);
    NSDictionary *chevAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:13.0 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.75]
    };
    [@"›" drawAtPoint:NSMakePoint(w - 21.0, 7.5) withAttributes:chevAttrs];

    // Clickable card area
    NSRect launchCard = NSMakeRect(12.0, 32.0, w - 24.0, 66.0);
    self.firefoxLaunchRect = launchCard;

    NSBezierPath *cardPath = [NSBezierPath bezierPathWithRoundedRect:launchCard xRadius:11.0 yRadius:11.0];
    [[NSColor colorWithWhite:1.0 alpha:0.06] setFill];
    [cardPath fill];
    [[[self firefoxOrange] colorWithAlphaComponent:0.30] setStroke];
    [cardPath setLineWidth:1.0];
    [cardPath stroke];

    NSRect iconRect = NSMakeRect(22.0, 41.0, 48.0, 48.0);
    if (self.firefoxIcon) {
        [self.firefoxIcon drawInRect:iconRect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
    }

    NSDictionary *titleAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:15.0 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.96]
    };
    NSDictionary *subAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.60]
    };
    [@"Firefox" drawAtPoint:NSMakePoint(80.0, 46.0) withAttributes:titleAttrs];
    [@"Click to open or focus" drawAtPoint:NSMakePoint(80.0, 67.0) withAttributes:subAttrs];

    // Small orange action arrow badge
    NSRect pillRect = NSMakeRect(w - 50.0, 53.0, 26.0, 24.0);
    NSBezierPath *pill = [NSBezierPath bezierPathWithRoundedRect:pillRect xRadius:8.0 yRadius:8.0];
    [[[self firefoxOrange] colorWithAlphaComponent:0.18] setFill];
    [pill fill];
    NSDictionary *arrowAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:12.0 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [self firefoxOrange]
    };
    [@"↗" drawAtPoint:NSMakePoint(w - 42.5, 57.5) withAttributes:arrowAttrs];

    [self drawPagerDotsAtY:h - 14.0];
}

- (void)drawExpandedClock {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    NSDate *now = [NSDate date];
    NSDateFormatter *ampmFmt = [[NSDateFormatter alloc] init];
    ampmFmt.dateFormat = @"a";
    NSString *ampm = [[ampmFmt stringFromDate:now] uppercaseString];

    NSDateFormatter *dateFmt = [[NSDateFormatter alloc] init];
    dateFmt.dateFormat = @"EEE · MMM d";
    NSString *dateStr = [[dateFmt stringFromDate:now] uppercaseString];

    NSDictionary *headerAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:9.5 weight:NSFontWeightHeavy],
        NSForegroundColorAttributeName: [self clockAccent],
        NSKernAttributeName: @(0.5)
    };
    [[NSString stringWithFormat:@"LIVE CLOCK · %@", dateStr] drawAtPoint:NSMakePoint(14.0, 11.5) withAttributes:headerAttrs];

    self.collapseRect = NSMakeRect(w - 28.0, 6.0, 22.0, 22.0);
    NSDictionary *chevAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:13.0 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.75]
    };
    [@"›" drawAtPoint:NSMakePoint(w - 21.0, 7.5) withAttributes:chevAttrs];

    // Retro bedside digital clock frame (outer bezel + inner LCD + subtle feet)
    NSRect outer = NSMakeRect(12.0, 32.0, w - 24.0, 66.0);
    self.clockLaunchRect = outer;
    NSBezierPath *outerPath = [NSBezierPath bezierPathWithRoundedRect:outer xRadius:11.0 yRadius:11.0];
    [[NSColor colorWithWhite:1.0 alpha:0.05] setFill];
    [outerPath fill];
    [[NSColor colorWithWhite:1.0 alpha:0.20] setStroke];
    [outerPath setLineWidth:1.2];
    [outerPath stroke];

    // Two tiny retro rubber feet at bottom corners of the clock bezel
    [[NSColor colorWithWhite:1.0 alpha:0.18] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(24.0, NSMaxY(outer) - 1.0, 22.0, 4.0) xRadius:2.0 yRadius:2.0] fill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(NSMaxX(outer) - 46.0, NSMaxY(outer) - 1.0, 22.0, 4.0) xRadius:2.0 yRadius:2.0] fill];

    NSRect inner = NSInsetRect(outer, 4.0, 4.0);
    NSBezierPath *innerPath = [NSBezierPath bezierPathWithRoundedRect:inner xRadius:8.0 yRadius:8.0];
    [[NSColor colorWithSRGBRed:0.035 green:0.045 blue:0.068 alpha:0.95] setFill];
    [innerPath fill];
    [[[self clockAccent] colorWithAlphaComponent:0.26] setStroke];
    [innerPath setLineWidth:0.8];
    [innerPath stroke];

    [self drawClockTimeInRect:inner showSeconds:YES];

    // Subtle AM/PM tag in top-right inside bezel
    NSDictionary *apAttrs = @{
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:8.5 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [[self clockAccent] colorWithAlphaComponent:0.85]
    };
    NSSize apSize = [ampm sizeWithAttributes:apAttrs];
    [ampm drawAtPoint:NSMakePoint(NSMaxX(inner) - apSize.width - 7.0, NSMinY(inner) + 5.0) withAttributes:apAttrs];

    [self drawPagerDotsAtY:h - 14.0];
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    [self resetHitRects];

    NSRect bounds = NSInsetRect(self.bounds, 0.5, 0.5);
    CGFloat radius = self.isCollapsed ? 12.0 : 14.0;
    NSBezierPath *bgPath = [NSBezierPath bezierPathWithRoundedRect:bounds xRadius:radius yRadius:radius];
    [[NSColor colorWithSRGBRed:0.062 green:0.072 blue:0.102 alpha:0.95] setFill];
    [bgPath fill];

    NSColor *borderColor = [NSColor colorWithWhite:1.0 alpha:0.15];
    if (self.currentPage == IslandPageSpotify && self.spotify.playing) {
        borderColor = [[self spotifyGreen] colorWithAlphaComponent:0.45];
    } else if (self.currentPage == IslandPageFirefox) {
        borderColor = [[self firefoxOrange] colorWithAlphaComponent:0.35];
    } else if (self.currentPage == IslandPageClock) {
        borderColor = [[self clockAccent] colorWithAlphaComponent:0.35];
    }
    [borderColor setStroke];
    [bgPath setLineWidth:1.0];
    [bgPath stroke];

    if (self.isCollapsed) {
        [self drawCollapsed];
        return;
    }

    switch (self.currentPage) {
        case IslandPageSpotify: [self drawExpandedSpotify]; break;
        case IslandPageFirefox: [self drawExpandedFirefox]; break;
        case IslandPageClock: [self drawExpandedClock]; break;
        default: [self drawExpandedGemini]; break;
    }
}

#pragma mark - Input Handling (Click + Trackpad Swipe)

- (void)scrollWheel:(NSEvent *)event {
    // Ignore trackpad inertia/momentum events so one flick never skips the middle widget
    if (event.momentumPhase != NSEventPhaseNone) {
        return;
    }

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (event.phase == NSEventPhaseBegan) {
        self.swipeAccumX = 0.0;
        self.swipeFiredInGesture = NO;
    } else if (event.phase == NSEventPhaseNone && (now - self.lastSwipeTime) > 0.45) {
        // Fallback reset for non-touch scroll wheels
        self.swipeAccumX = 0.0;
        self.swipeFiredInGesture = NO;
    }

    if (event.phase == NSEventPhaseEnded || event.phase == NSEventPhaseCancelled) {
        self.swipeAccumX = 0.0;
        self.swipeFiredInGesture = NO;
        return;
    }

    if (self.swipeFiredInGesture) {
        return;
    }

    CGFloat dx = event.scrollingDeltaX;
    CGFloat dy = event.scrollingDeltaY;

    // Only react to predominantly horizontal swipes
    if (fabs(dx) > fabs(dy) * 1.2 && fabs(dx) > 0.5) {
        self.swipeAccumX += dx;
        if (fabs(self.swipeAccumX) >= 42.0) {
            // Natural scrolling: swipe left (negative dx) moves to next page (+1)
            NSInteger step = (self.swipeAccumX < 0) ? 1 : -1;
            self.swipeFiredInGesture = YES;
            self.lastSwipeTime = now;
            self.swipeAccumX = 0.0;
            [self.delegate didSwipeByDelta:step];
        }
    }
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint pt = [self convertPoint:event.locationInWindow fromView:nil];

    // Check pager dots first (works in both collapsed & expanded)
    for (NSInteger i = 0; i < IslandPageCount; i++) {
        if (!NSIsEmptyRect(_pagerDotRects[i]) && NSPointInRect(pt, _pagerDotRects[i])) {
            [self.delegate didSelectPage:(IslandPage)i];
            return;
        }
    }

    if (!NSIsEmptyRect(self.refreshRect) && NSPointInRect(pt, self.refreshRect)) {
        [self.delegate didClickRefresh];
        return;
    }
    if (!NSIsEmptyRect(self.collapseRect) && NSPointInRect(pt, self.collapseRect)) {
        [self.delegate didClickToggleCollapse];
        return;
    }
    if (!NSIsEmptyRect(self.spotifyPrevRect) && NSPointInRect(pt, self.spotifyPrevRect)) {
        [self.delegate didSpotifyCommand:@"previous track"];
        return;
    }
    if (!NSIsEmptyRect(self.spotifyPlayPauseRect) && NSPointInRect(pt, self.spotifyPlayPauseRect)) {
        if (self.isCollapsed) {
            [self.delegate didClickToggleCollapse];
        } else {
            [self.delegate didSpotifyCommand:@"playpause"];
        }
        return;
    }
    if (!NSIsEmptyRect(self.spotifyNextRect) && NSPointInRect(pt, self.spotifyNextRect)) {
        [self.delegate didSpotifyCommand:@"next track"];
        return;
    }
    if (!NSIsEmptyRect(self.firefoxLaunchRect) && NSPointInRect(pt, self.firefoxLaunchRect)) {
        [self.delegate didLaunchFirefox];
        return;
    }
    if (!NSIsEmptyRect(self.clockLaunchRect) && NSPointInRect(pt, self.clockLaunchRect)) {
        if (self.isCollapsed) {
            [self.delegate didClickToggleCollapse];
        } else {
            [self.delegate didOpenClockApp];
        }
        return;
    }
    [self.window performWindowDragWithEvent:event];
}

@end

@interface HUDPanel : NSPanel
@end
@implementation HUDPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface AppDelegate : NSObject <NSApplicationDelegate, HUDCanvasDelegate>
@property (nonatomic, strong) HUDPanel *panel;
@property (nonatomic, strong) HUDCanvasView *canvas;
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) NSTimer *clockTimer;
@property (nonatomic, strong) NSTimer *networkTimer;
@property (nonatomic, strong) NSTimer *secondTickTimer;
@property (nonatomic, copy) NSString *scriptPath;
@end

@implementation AppDelegate

- (NSSize)sizeForPage:(IslandPage)page collapsed:(BOOL)collapsed {
    if (collapsed) {
        switch (page) {
            case IslandPageSpotify: return NSMakeSize(46.0, 92.0);
            case IslandPageFirefox: return NSMakeSize(46.0, 92.0);
            case IslandPageClock: return NSMakeSize(126.0, 62.0);
            default: return NSMakeSize(46.0, 300.0);
        }
    }
    switch (page) {
        case IslandPageSpotify: return NSMakeSize(248.0, 126.0);
        case IslandPageFirefox: return NSMakeSize(248.0, 126.0);
        case IslandPageClock: return NSMakeSize(248.0, 126.0);
        default: return NSMakeSize(248.0, 352.0);
    }
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

    NSString *home = NSHomeDirectory();
    self.scriptPath = [home stringByAppendingPathComponent:@"agy-toolkit/bin/statusline.py"];
    NSString *firefoxAsset = [home stringByAppendingPathComponent:@"agy-toolkit/assets/firefox_classic.png"];
    NSImage *ffImg = [[NSImage alloc] initWithContentsOfFile:firefoxAsset];

    NSSize startSize = [self sizeForPage:IslandPageGemini collapsed:NO];
    self.panel = [[HUDPanel alloc] initWithContentRect:NSMakeRect(0, 0, startSize.width, startSize.height)
                                             styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                               backing:NSBackingStoreBuffered
                                                 defer:NO];
    self.panel.level = NSFloatingWindowLevel;
    self.panel.collectionBehavior = (NSWindowCollectionBehaviorCanJoinAllSpaces |
                                     NSWindowCollectionBehaviorFullScreenAuxiliary |
                                     NSWindowCollectionBehaviorStationary);
    self.panel.opaque = NO;
    self.panel.backgroundColor = [NSColor clearColor];
    self.panel.hasShadow = YES;

    self.canvas = [[HUDCanvasView alloc] initWithFrame:NSMakeRect(0, 0, startSize.width, startSize.height)];
    self.canvas.delegate = self;
    self.canvas.currentPage = IslandPageGemini;
    self.canvas.fiveHour = [[BucketData alloc] init];
    self.canvas.weekly = [[BucketData alloc] init];
    self.canvas.context = [[ContextData alloc] init];
    self.canvas.spotify = [[SpotifyData alloc] init];
    self.canvas.firefoxIcon = ffImg;
    self.canvas.updatedAtLocal = @"Syncing…";
    self.panel.contentView = self.canvas;

    [self snapToRightEdge];
    [self.panel orderFrontRegardless];

    [[NSDistributedNotificationCenter defaultCenter] addObserver:self
                                                        selector:@selector(handleSpotifyNotification:)
                                                            name:@"com.spotify.client.PlaybackStateChanged"
                                                          object:nil];
    [self refreshSpotifyState];

    [self setupStatusBar];
    [self loadCachedMetrics];
    [self refreshFromNetwork];

    self.clockTimer = [NSTimer scheduledTimerWithTimeInterval:5.0
                                                       target:self
                                                     selector:@selector(loadCachedMetrics)
                                                     userInfo:nil
                                                      repeats:YES];
    self.networkTimer = [NSTimer scheduledTimerWithTimeInterval:60.0
                                                         target:self
                                                       selector:@selector(refreshFromNetwork)
                                                       userInfo:nil
                                                        repeats:YES];
    self.secondTickTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                            target:self
                                                          selector:@selector(tickLiveClock)
                                                          userInfo:nil
                                                           repeats:YES];
}

- (void)tickLiveClock {
    if (self.canvas.currentPage == IslandPageClock && self.panel.isVisible) {
        [self.canvas setNeedsDisplay:YES];
    }
}

- (void)resizePanelKeepingRightCenterAnimated:(BOOL)animate {
    NSScreen *screen = self.panel.screen ?: [NSScreen mainScreen];
    NSSize targetSize = [self sizeForPage:self.canvas.currentPage collapsed:self.canvas.isCollapsed];
    NSRect cur = self.panel.frame;
    CGFloat maxRight = screen ? (NSMaxX(screen.visibleFrame) - 6.0) : NSMaxX(cur);
    CGFloat newX = fmin(maxRight - targetSize.width, NSMaxX(cur) - targetSize.width);
    CGFloat newY = NSMidY(cur) - (targetSize.height / 2.0);
    if (screen) {
        NSRect vf = screen.visibleFrame;
        newY = fmax(NSMinY(vf) + 8.0, fmin(NSMaxY(vf) - targetSize.height - 8.0, newY));
    }
    [self.panel setFrame:NSMakeRect(newX, newY, targetSize.width, targetSize.height) display:YES animate:animate];
    [self.canvas setFrame:NSMakeRect(0, 0, targetSize.width, targetSize.height)];
    [self.canvas setNeedsDisplay:YES];
}

- (void)snapToRightEdge {
    NSScreen *screen = self.panel.screen ?: [NSScreen mainScreen];
    if (!screen) return;
    NSRect vf = screen.visibleFrame;
    NSSize sz = [self sizeForPage:self.canvas.currentPage collapsed:self.canvas.isCollapsed];
    CGFloat x = NSMaxX(vf) - sz.width - 8.0;
    CGFloat y = NSMidY(vf) - (sz.height / 2.0);
    [self.panel setFrame:NSMakeRect(x, y, sz.width, sz.height) display:YES animate:YES];
    [self.canvas setFrame:NSMakeRect(0, 0, sz.width, sz.height)];
    [self.canvas setNeedsDisplay:YES];
}

#pragma mark - Delegate Actions

- (void)didClickRefresh {
    [self refreshFromNetwork];
}

- (void)didClickToggleCollapse {
    self.canvas.isCollapsed = !self.canvas.isCollapsed;
    [self resizePanelKeepingRightCenterAnimated:YES];
    if (!self.canvas.isCollapsed && self.canvas.currentPage == IslandPageSpotify) {
        [self refreshSpotifyState];
    }
}

- (void)didSelectPage:(IslandPage)page {
    if (page < 0 || page >= IslandPageCount) return;
    self.canvas.currentPage = page;
    [self resizePanelKeepingRightCenterAnimated:YES];
    if (page == IslandPageSpotify) {
        [self refreshSpotifyState];
    }
}

- (void)didSwipeByDelta:(NSInteger)delta {
    NSInteger next = (self.canvas.currentPage + delta + IslandPageCount) % IslandPageCount;
    [self didSelectPage:(IslandPage)next];
}

- (void)didLaunchFirefox {
    NSURL *appURL = [NSURL fileURLWithPath:@"/Applications/Firefox.app"];
    NSWorkspaceOpenConfiguration *config = [NSWorkspaceOpenConfiguration configuration];
    config.activates = YES;
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:appURL
                                          configuration:config
                                      completionHandler:nil];
}

- (void)didOpenClockApp {
    NSURL *appURL = [NSURL fileURLWithPath:@"/System/Applications/Clock.app"];
    NSWorkspaceOpenConfiguration *config = [NSWorkspaceOpenConfiguration configuration];
    config.activates = YES;
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:appURL
                                          configuration:config
                                      completionHandler:nil];
}

- (void)showGeminiPage { [self didSelectPage:IslandPageGemini]; [self.panel orderFrontRegardless]; }
- (void)showSpotifyPage { [self didSelectPage:IslandPageSpotify]; [self.panel orderFrontRegardless]; }
- (void)showFirefoxPage { [self didSelectPage:IslandPageFirefox]; [self.panel orderFrontRegardless]; }
- (void)showClockPage { [self didSelectPage:IslandPageClock]; [self.panel orderFrontRegardless]; }

#pragma mark - Spotify Local Control

- (void)handleSpotifyNotification:(NSNotification *)note {
    NSDictionary *info = note.userInfo;
    if ([info isKindOfClass:[NSDictionary class]]) {
        NSString *state = info[@"Player State"];
        NSString *name = info[@"Name"];
        NSString *artist = info[@"Artist"];
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([state isKindOfClass:[NSString class]]) {
                self.canvas.spotify.running = ![state isEqualToString:@"Stopped"];
                self.canvas.spotify.playing = [state isEqualToString:@"Playing"];
            }
            if ([name isKindOfClass:[NSString class]]) {
                self.canvas.spotify.title = name;
            }
            if ([artist isKindOfClass:[NSString class]]) {
                self.canvas.spotify.artist = artist;
            }
            [self.canvas setNeedsDisplay:YES];
        });
    }
    [self refreshSpotifyState];
}

- (NSString *)runAppleScript:(NSString *)source {
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/osascript"];
    task.arguments = @[@"-e", source];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = [NSPipe pipe];
    NSError *err = nil;
    if (![task launchAndReturnError:&err]) return nil;
    [task waitUntilExit];
    NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
    NSString *out = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return [out stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (void)refreshSpotifyState {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *script =
            @"if application \"Spotify\" is running then\n"
             "  tell application \"Spotify\"\n"
             "    set pState to (player state as string)\n"
             "    if pState is \"stopped\" then\n"
             "      return \"stopped\"\n"
             "    end if\n"
             "    return pState & linefeed & (name of current track) & linefeed & (artist of current track)\n"
             "  end tell\n"
             "else\n"
             "  return \"not_running\"\n"
             "end if";
        NSString *res = [self runAppleScript:script];
        if (!res || res.length == 0) return;
        NSArray<NSString *> *parts = [res componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        NSString *pState = parts.count > 0 ? parts[0] : @"not_running";
        NSString *title = parts.count > 1 ? parts[1] : @"";
        NSString *artist = parts.count > 2 ? parts[2] : @"";
        dispatch_async(dispatch_get_main_queue(), ^{
            self.canvas.spotify.running = ![pState isEqualToString:@"not_running"];
            self.canvas.spotify.playing = [pState isEqualToString:@"playing"];
            self.canvas.spotify.title = title;
            self.canvas.spotify.artist = artist;
            [self.canvas setNeedsDisplay:YES];
        });
    });
}

- (void)didSpotifyCommand:(NSString *)cmd {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *script = [NSString stringWithFormat:
            @"if application \"Spotify\" is running then\n"
             "  tell application \"Spotify\" to %@\n"
             "end if", cmd];
        [self runAppleScript:script];
        usleep(120000);
        [self refreshSpotifyState];
    });
}

#pragma mark - Gemini Data Polling

- (NSData *)runScriptWithArgs:(NSArray<NSString *> *)args {
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/python3"];
    NSMutableArray *allArgs = [NSMutableArray arrayWithObject:self.scriptPath];
    [allArgs addObjectsFromArray:args];
    task.arguments = allArgs;

    NSMutableDictionary *env = [NSMutableDictionary dictionaryWithDictionary:[[NSProcessInfo processInfo] environment]];
    NSString *extra = [NSString stringWithFormat:@"%@/.local/bin:/opt/homebrew/bin:/usr/local/bin", NSHomeDirectory()];
    env[@"PATH"] = [NSString stringWithFormat:@"%@:%@", extra, env[@"PATH"] ?: @"/usr/bin:/bin"];
    task.environment = env;

    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = [NSPipe pipe];

    NSError *err = nil;
    if (![task launchAndReturnError:&err]) {
        return nil;
    }
    [task waitUntilExit];
    return [[pipe fileHandleForReading] readDataToEndOfFile];
}

- (void)applyJSONData:(NSData *)data {
    if (!data) return;
    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![json isKindOfClass:[NSDictionary class]]) return;

    dispatch_async(dispatch_get_main_queue(), ^{
        self.canvas.ok = [json[@"ok"] boolValue];
        self.canvas.updatedAtLocal = json[@"updated_at_local"] ?: @"—";

        NSDictionary *fh = json[@"five_hour"];
        if ([fh isKindOfClass:[NSDictionary class]]) {
            self.canvas.fiveHour.quotaUsedPct = [fh[@"quota_used_pct"] doubleValue];
            self.canvas.fiveHour.quotaRemainingPct = [fh[@"quota_remaining_pct"] doubleValue];
            self.canvas.fiveHour.clockElapsedPct = [fh[@"clock_elapsed_pct"] doubleValue];
            self.canvas.fiveHour.timeLeftLabel = fh[@"time_left_label"] ?: @"—";
            self.canvas.fiveHour.resetLocalLabel = fh[@"reset_local_label"] ?: @"—";
            self.canvas.fiveHour.active = [fh[@"active"] boolValue];
        }

        NSDictionary *wk = json[@"weekly"];
        if ([wk isKindOfClass:[NSDictionary class]]) {
            self.canvas.weekly.quotaUsedPct = [wk[@"quota_used_pct"] doubleValue];
            self.canvas.weekly.quotaRemainingPct = [wk[@"quota_remaining_pct"] doubleValue];
            self.canvas.weekly.clockElapsedPct = [wk[@"clock_elapsed_pct"] doubleValue];
            self.canvas.weekly.timeLeftLabel = wk[@"time_left_label"] ?: @"—";
            self.canvas.weekly.resetLocalLabel = wk[@"reset_local_label"] ?: @"—";
            self.canvas.weekly.active = [wk[@"active"] boolValue];
        }

        NSDictionary *ctx = json[@"context"];
        if ([ctx isKindOfClass:[NSDictionary class]]) {
            self.canvas.context.tokens = [ctx[@"tokens"] integerValue];
            self.canvas.context.tokensLabel = ctx[@"tokens_label"] ?: @"0k";
            self.canvas.context.targetLabel = ctx[@"target_label"] ?: @"350k";
            self.canvas.context.handoverPct = [ctx[@"handover_pct"] doubleValue];
            self.canvas.context.windowPct = [ctx[@"window_pct"] doubleValue];
            self.canvas.context.cacheHitPct = [ctx[@"cache_hit_pct"] doubleValue];
            id burnVal = ctx[@"last_turn_burn_pct"];
            if (burnVal && burnVal != [NSNull null]) {
                self.canvas.context.hasLastTurnBurn = YES;
                self.canvas.context.lastTurnBurnPct = [burnVal doubleValue];
            } else {
                self.canvas.context.hasLastTurnBurn = NO;
                self.canvas.context.lastTurnBurnPct = 0.0;
            }
            self.canvas.context.status = ctx[@"status"] ?: @"SHARP";
            self.canvas.context.source = ctx[@"source"] ?: @"APP";
            self.canvas.context.active = [ctx[@"active"] boolValue];
        }

        if (self.statusItem.button) {
            self.statusItem.button.title = [NSString stringWithFormat:@"⚡ %.0f%% · %@",
                                            self.canvas.fiveHour.quotaUsedPct,
                                            self.canvas.context.tokensLabel ?: @"0k"];
        }
        [self.canvas setNeedsDisplay:YES];
    });
}

- (void)loadCachedMetrics {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSData *data = [self runScriptWithArgs:@[@"--json"]];
        [self applyJSONData:data];
    });
}

- (void)refreshFromNetwork {
    if (self.canvas.isRefreshing) return;
    self.canvas.isRefreshing = YES;
    [self.canvas setNeedsDisplay:YES];

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [self runScriptWithArgs:@[@"--refresh"]];
        NSData *data = [self runScriptWithArgs:@[@"--json"]];
        [self applyJSONData:data];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.canvas.isRefreshing = NO;
            [self.canvas setNeedsDisplay:YES];
        });
    });
}

#pragma mark - Menu Bar

- (void)toggleVisibility {
    if (self.panel.isVisible) {
        [self.panel orderOut:nil];
    } else {
        [self.panel orderFrontRegardless];
    }
}

- (void)quitApp {
    [NSApp terminate:nil];
}

- (void)setupStatusBar {
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    if (self.statusItem.button) {
        self.statusItem.button.title = @"⚡";
        self.statusItem.button.toolTip = @"Personal Dynamic Island (Gemini · Spotify · Firefox)";
    }
    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"Gemini Tracker" action:@selector(showGeminiPage) keyEquivalent:@"1"];
    [menu addItemWithTitle:@"Spotify Controls" action:@selector(showSpotifyPage) keyEquivalent:@"2"];
    [menu addItemWithTitle:@"Firefox Launcher" action:@selector(showFirefoxPage) keyEquivalent:@"3"];
    [menu addItemWithTitle:@"Live Clock" action:@selector(showClockPage) keyEquivalent:@"4"];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Collapse / Expand Island" action:@selector(didClickToggleCollapse) keyEquivalent:@""];
    [menu addItemWithTitle:@"Snap Island to Right Edge" action:@selector(snapToRightEdge) keyEquivalent:@""];
    [menu addItemWithTitle:@"Show / Hide Island" action:@selector(toggleVisibility) keyEquivalent:@""];
    [menu addItemWithTitle:@"Refresh Quota Now" action:@selector(refreshFromNetwork) keyEquivalent:@"r"];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Quit Island HUD" action:@selector(quitApp) keyEquivalent:@"q"];
    for (NSMenuItem *item in menu.itemArray) {
        item.target = self;
    }
    self.statusItem.menu = menu;
}

@end

int main(int argc, const char * argv[]) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        AppDelegate *delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
